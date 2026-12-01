-- Run through tests/integration/startup-init.lua to exercise real Lazy loading.
local api = vim.api
local image_capable = vim.fn.executable "magick" == 1 or vim.fn.executable "convert" == 1
local png
if image_capable then
    local source = vim.fn.getcwd() .. "/tests/fixtures/notebook.png"
    local fd = assert(vim.uv.fs_open(source, "r", 0))
    png = vim.base64.encode(assert(vim.uv.fs_read(fd, assert(vim.uv.fs_fstat(fd)).size, 0)))
    vim.uv.fs_close(fd)
    local terminal = require "snacks.image.terminal"
    terminal.detect = function(callback)
        if callback then
            callback({ terminal = "ghostty", version = "test" })
        end
    end
    terminal.env = function()
        return { name = "ghostty", supported = true, placeholders = true }
    end
    terminal.request = function() end
end
local outputs = {}
if png then
    outputs[1] = { output_type = "display_data", data = { ["image/png"] = png }, metadata = vim.empty_dict() }
end
local temp = vim.fn.tempname() .. " notebook with spaces.ipynb"
vim.fn.writefile({
    vim.json.encode({
        nbformat = 4,
        nbformat_minor = 5,
        metadata = { language_info = { name = "python" } },
        cells = {
            { id = "text", cell_type = "markdown", source = "# Heading\n\n$$x^2$$", metadata = vim.empty_dict() },
            {
                id = "code",
                cell_type = "code",
                source = "print(42)",
                metadata = vim.empty_dict(),
                execution_count = vim.NIL,
                outputs = outputs,
            },
        },
    }),
}, temp)
assert(package.loaded.notebook, "notebook reader registers before the first file opens")
vim.cmd.NotebookOpen(temp)
local notebook = require "notebook"
local buf = api.nvim_get_current_buf()
local state = assert(notebook.state(buf), "NotebookOpen must open the local plugin view")
assert(vim.bo[buf].filetype == "notebook" and not vim.bo[buf].modifiable)
assert(require("render-markdown.core.manager").attached(buf), "Markdown renderer attaches to the notebook view")
assert(not state.worker, "rendering a notebook must not start a kernel")
assert(vim.fn.maparg("<F5>", "n", false, true).buffer == 1, "F5 keeps run-cell semantics in notebook views")
assert(vim.fn.maparg("[c", "n", false, true).buffer == 1, "cell navigation is local to the view")
vim.wait(300)
local parser_ok = pcall(vim.treesitter.get_parser, buf, "markdown")
if parser_ok then
    require("render-markdown").buf_enable()
    api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
    assert(
        vim.wait(5000, function()
            for name, ns in pairs(api.nvim_get_namespaces()) do
                if name == "render-markdown.nvim" and #api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}) > 0 then
                    return true
                end
            end
            return false
        end),
        "Markdown rendering must produce decorations when its parser is installed"
    )
end
if image_capable then
    local ns = require("snacks.image.placement").ns
    local function visible()
        for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
            if mark[4].virt_text or mark[4].virt_lines then
                return true
            end
        end
        return false
    end
    assert(vim.wait(5000, visible, 20), "notebook images must create inline placements alongside Markdown")
    local anchor = api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})[1][1]
    state.states[2] = "running"
    notebook.save()
    state.states[2] = nil
    notebook.save()
    vim.wait(300)
    assert(visible(), "images stay visible after execution-status redraws settle")
    assert(
        api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})[1][1] == anchor,
        "status updates retain the original image anchor"
    )
end
-- Ordinary file opening uses the new reader, without Jupytext or Quarto.
local other = temp .. ".auto.ipynb"
vim.fn.writefile(vim.fn.readfile(temp), other)
vim.cmd.edit(other)
local auto = api.nvim_get_current_buf()
assert(notebook.state(auto) and vim.bo[auto].filetype == "notebook")
assert(vim.bo[auto].buftype == "", "ordinary notebook files remain eligible for workspace sessions")
assert(not package.loaded.jupytext, "ordinary .ipynb reads must not run Jupytext conversion")
local changed = vim.deepcopy(notebook.state(auto).doc.data)
changed.metadata.external = true
vim.fn.writefile({ vim.json.encode(changed) }, other)
vim.cmd.edit({ bang = true })
assert(notebook.state(auto).doc.data.metadata.external, "native reload must refresh the notebook model")
vim.fn.delete(other)
-- Leave rendering buffers alive until exit; kernel cleanup is tested separately.
vim.fn.delete(temp)
print "PASS: notebook command, Markdown renderer decorations, and local cell mappings"
