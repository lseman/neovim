local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:append(root .. "/after")
local api = vim.api
local temp = vim.fn.tempname() .. " project ' $literal"
local inherited = { path = vim.env.PATH, venv = vim.env.VIRTUAL_ENV }
local buffers = {}
local python = vim.fn.exepath "python3"
for _, name in ipairs({ "a", "b" }) do
    local dir = temp .. "/" .. name
    vim.fn.mkdir(dir .. "/.venv/bin", "p")
    vim.fn.writefile({ "#!/bin/sh", "exec " .. vim.fn.shellescape(python) .. ' "$@"' }, dir .. "/.venv/bin/python")
    vim.fn.setfperm(dir .. "/.venv/bin/python", "rwx------")
    vim.fn.writefile(
        { "#!/bin/sh", [[printf '%s\n' "$VIRTUAL_ENV" "$PWD" "$@" > "$VIRTUAL_ENV/../conversion.txt"]] },
        dir .. "/.venv/bin/jupytext"
    )
    vim.fn.setfperm(dir .. "/.venv/bin/jupytext", "rwx------")
    vim.fn.writefile({
        "import os, json",
        "with open('result.json', 'w') as f: json.dump([os.getcwd(), os.environ.get('VIRTUAL_ENV')], f)",
    }, dir .. "/main.py")
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/main.py"))
    buffers[name] = api.nvim_get_current_buf()
end
local runner = require "features.python"
runner.setup({ shell = "/bin/sh", notify = false, clear_terminal = false })
local jobs = {}
for _, name in ipairs({ "a", "b" }) do
    api.nvim_set_current_buf(buffers[name])
    runner.run_file()
    jobs[name] = runner.terminal.status().terminal_job
    local output = temp .. "/" .. name .. "/result.json"
    assert(
        vim.wait(3000, function()
            local ok, result = pcall(function()
                return vim.json.decode(table.concat(vim.fn.readfile(output), "\n"))
            end)
            return ok and result[1] == temp .. "/" .. name and result[2] == temp .. "/" .. name .. "/.venv"
        end),
        "Python must run with its source project's cwd and environment"
    )
end
assert(jobs.a ~= jobs.b, "projects must not share a shell environment")
api.nvim_set_current_buf(buffers.a)
runner.toggle_terminal()
assert(runner.terminal.status().terminal_job == jobs.a, "returning to a project reuses its shell")
runner.close_terminal()
api.nvim_set_current_buf(buffers.a)
runner.repeat_last()
assert(runner.terminal.status().terminal_job == jobs.b, "repeat retains the original project even from another buffer")
runner.close_terminal()

api.nvim_set_current_buf(buffers.a)
for _, name in ipairs({ "a", "b" }) do
    api.nvim_set_current_buf(buffers[name])
    runner.run_code "print('same snippet')"
end
local entries = vim.tbl_filter(function(entry)
    return entry.command:find("same snippet", 1, true)
end, runner.state.history)
assert(#entries == 2, "identical commands from different projects remain separate history entries")
local select = vim.ui.select
vim.ui.select = function(_, _, callback)
    callback(entries[2])
end
runner.run_from_history()
vim.ui.select = select
assert(runner.terminal.status().context.root == temp .. "/a", "history selection restores its original project")
runner.close_terminal()
api.nvim_set_current_buf(buffers.b)
runner.toggle_terminal()
runner.close_terminal()
api.nvim_set_current_buf(buffers.a)
package.loaded["jupytext.commands"] = {}
require("features.notebooks.jupytext").setup()
require("jupytext.commands").run_jupytext_command(vim.fn.shellescape "input ' $literal.ipynb", {
    ["--to"] = "quarto",
    ["--output"] = vim.fn.shellescape "out ' $literal.qmd",
})
local converted = vim.fn.readfile(temp .. "/a/conversion.txt")
assert(converted[1] == temp .. "/a/.venv" and converted[2] == temp .. "/a")
assert(converted[3] == "input ' $literal.ipynb", "adapter preserves literal shell-escaped plugin arguments")
assert(vim.tbl_contains(converted, "--output=out ' $literal.qmd"))

vim.fn.writefile({ "editor:", "  render-on-save: false" }, temp .. "/a/_quarto.yaml")
vim.fn.writefile(
    { "#!/bin/sh", [[printf '%s\n' "$VIRTUAL_ENV" "$PWD" "$@" > "$VIRTUAL_ENV/../preview.txt"]] },
    temp .. "/a/.venv/bin/quarto"
)
vim.fn.setfperm(temp .. "/a/.venv/bin/quarto", "rwx------")
QuartoConfig = { closePreviewOnExit = true }
local tab = api.nvim_get_current_tabpage()
require("features.notebooks.preview").open()
assert(api.nvim_get_current_tabpage() == tab, "preview restores the source tab")
assert(vim.wait(3000, function()
    return vim.fn.filereadable(temp .. "/a/preview.txt") == 1
end))
local preview = vim.fn.readfile(temp .. "/a/preview.txt")
assert(preview[1] == temp .. "/a/.venv" and preview[2] == temp .. "/a")
assert(preview[3] == "preview" and vim.tbl_contains(preview, "--no-watch-inputs"))
local output = vim.b[buffers.a].quartoOutputBuf
api.nvim_buf_delete(buffers.a, { force = true })
assert(
    vim.wait(100, function()
        return not api.nvim_buf_is_valid(output)
    end),
    "deleting a notebook closes its preview"
)

local config = { root_dir = temp .. "/a", settings = { basedpyright = { existing = true } } }
local override = dofile(root .. "/after/lsp/basedpyright.lua")
override.before_init({}, config)
assert(config.settings.python.pythonPath == temp .. "/a/.venv/bin/python")
assert(config.settings.basedpyright.existing, "interpreter injection preserves existing server settings")
assert(vim.lsp.config.clangd.offset_encoding == "utf-16", "native LSP discovers after/lsp overrides")
assert(vim.env.PATH == inherited.path and vim.env.VIRTUAL_ENV == inherited.venv)
vim.fn.delete(temp, "rf")
print "PASS: project-specific Python jobs, shell reuse, repeat context, Jupytext arguments, native LSP overrides"
