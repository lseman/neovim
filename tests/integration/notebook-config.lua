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
outputs[#outputs + 1] = {
    output_type = "display_data",
    metadata = vim.empty_dict(),
    data = { ["text/html"] = table.concat(vim.fn.readfile(vim.fn.getcwd() .. "/tests/fixtures/dataframe.html"), "\n") },
}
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
    api.nvim_win_set_cursor(0, { state.spans[2].source + 1, 0 })
    notebook.toggle_output()
    local image_lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    for _, line in ipairs(image_lines) do
        assert(not line:find("![Notebook image]", 1, true), "collapsed image output must leave the view")
    end
    local image_paths = vim.fn.glob(vim.fn.stdpath "cache" .. "/notebook.nvim/images/*.png", false, true)
    assert(#image_paths > 0, "collapsing output must retain its cached image data")
    notebook.toggle_output()
    assert(vim.wait(5000, visible, 20), "expanding output restores real image placements")
end
api.nvim_win_set_cursor(0, { state.spans[2].source + 1, 0 })
vim.cmd.NotebookTable()
local inspector = api.nvim_get_current_buf()
assert(vim.bo[inspector].buftype == "nofile" and not vim.bo[inspector].modifiable and not vim.wo.wrap)
assert(
    table
        .concat(api.nvim_buf_get_lines(inspector, 0, -1, false), "\n")
        :find("long value that must remain intact", 1, true)
)
vim.fn.maparg("q", "n", false, true).callback()
assert(
    api.nvim_get_current_buf() == buf and not api.nvim_buf_is_valid(inspector),
    "real-config table inspector closes without losing the notebook"
)
api.nvim_win_set_cursor(0, { state.spans[1].source + 1, 0 })
assert(vim.fn.maparg("<CR>", "n", false, true).desc == "Edit notebook cell")
local cell_editor = notebook.edit()
local editor_window = api.nvim_get_current_win()
api.nvim_buf_set_lines(cell_editor, 0, -1, false, { "# Revised heading" })
local shift_enter = vim.fn.maparg("<S-CR>", "i", false, true)
assert(shift_enter.buffer == 1 and shift_enter.callback, "source editors provide apply/run/advance in insert mode")
shift_enter.callback()
assert(
    vim.wait(1000, function()
        return api.nvim_get_current_buf() == buf and not vim.bo[cell_editor].modified
    end),
    "Shift+Enter applies source and returns to the rendered view"
)
assert(
    state.doc.data.cells[1].source == "# Revised heading" and not state.worker,
    "Markdown advance never starts a kernel"
)
assert(require("notebook.render").cell_at(state.spans, api.nvim_win_get_cursor(0)[1] - 1) == 2)
api.nvim_win_close(editor_window, true)
local old_select = vim.ui.select
vim.ui.select = function(items, _, callback)
    for _, action in ipairs(items) do
        if action.label == "Insert code cell below" then
            callback(action)
            return
        end
    end
    error "insert action missing"
end
vim.cmd.NotebookActions()
vim.ui.select = old_select
assert(#state.doc.data.cells == 3)
vim.cmd.NotebookUndo()
assert(#state.doc.data.cells == 2, "full-config notebook history restores cell layout")
notebook.save()
api.nvim_win_set_cursor(0, { state.spans[2].source + 1, 0 })
notebook.fold_section(true)
api.nvim_exec_autocmds("BufWinEnter", { buffer = buf })
vim.wait(50)
assert(vim.wo.foldexpr:find("notebook.outline", 1, true), "native config folding must respect notebook section folds")
local saved_select = vim.ui.select
vim.ui.select = function(items, _, callback)
    for _, entry in ipairs(items) do
        if entry.index == 2 then
            callback(entry)
            return
        end
    end
    error "code-cell outline entry missing"
end
vim.cmd.NotebookOutline()
vim.ui.select = saved_select
assert(vim.fn.foldclosed(api.nvim_win_get_cursor(0)[1]) == -1, "full-config outline navigation opens its section")
-- Ordinary file opening uses the new reader, without Jupytext or Quarto.
local other = temp .. ".auto.ipynb"
vim.fn.writefile(vim.fn.readfile(temp), other)
vim.cmd.edit(other)
local auto = api.nvim_get_current_buf()
assert(notebook.state(auto) and vim.bo[auto].filetype == "notebook")
assert(vim.bo[auto].buftype == "", "ordinary notebook files remain eligible for workspace sessions")
assert(not package.loaded.jupytext, "ordinary .ipynb reads must not run Jupytext conversion")
api.nvim_win_set_cursor(0, { notebook.state(auto).spans[1].source + 1, 0 })
local reload_editor = notebook.edit()
vim.cmd.close()
local changed = vim.deepcopy(notebook.state(auto).doc.data)
changed.metadata.external = true
vim.fn.writefile({ vim.json.encode(changed) }, other)
vim.cmd.edit({ bang = true })
assert(notebook.state(auto).doc.data.metadata.external, "native reload must refresh the notebook model")
assert(
    notebook.state(auto).editor_cells[reload_editor] == notebook.state(auto).doc.data.cells[1],
    "native reload rebinds cell editors by ID"
)

vim.fn.delete(other)
-- Leave rendering buffers alive until exit; kernel cleanup is tested separately.
vim.fn.delete(temp)
print "PASS: notebook command, Markdown renderer decorations, and local cell mappings"
