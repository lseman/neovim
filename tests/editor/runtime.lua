-- Run: nvim --headless -u NONE -i NONE -l tests/editor/runtime.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.g.mapleader = " "
local api = vim.api
local registration_count = #api.nvim_get_autocmds({})
for _, name in ipairs({
    "autocmds",
    "keymaps",
    "diagnostics",
    "highlight",
    "cheatsheet",
    "python",
    "workflows",
    "commands",
}) do
    assert(type(require("config." .. name).setup) == "function")
end
assert(#api.nvim_get_autocmds({}) == registration_count, "requiring configuration must not register editor callbacks")
assert(vim.fn.exists ":Cheatsheet" == 0 and vim.fn.exists ":Rconf" == 0)
assert(require "config.cheatsheet" == require "features.cheatsheet", "legacy cheatsheet uses the same live instance")
assert(
    require "config.environment" == require "features.python.environment",
    "legacy environment import shares discovery"
)
assert(require "plugins.lsp.signature" == require "editor.lsp.signature")
assert(require "plugins.lsp.interactive-rename" == require "editor.lsp.rename")
assert(require "config.buffer" == require "editor.buffer", "legacy buffer policy shares the canonical module")
assert(require "config.dashboard" == require "features.dashboard")
assert(require "config.cmp" == require "config.completion")
assert(require "editor.completion" == require "editor.lsp.capabilities")
local environment = require "features.python.environment"
local inherited_env, inherited_path = vim.env.VIRTUAL_ENV, vim.env.PATH
local temp = vim.fn.tempname()
vim.fn.mkdir(temp .. "/project/.venv/bin", "p")
vim.fn.mkdir(temp .. "/outside", "p")
vim.fn.writefile({ "#!/bin/sh", "echo Python-test" }, temp .. "/project/.venv/bin/python")
vim.fn.setfperm(temp .. "/project/.venv/bin/python", "rwx------")
package.loaded["config.env"] = { notify_loaded = function() end }
local context = require("features.python.context").resolve(temp .. "/project/main.py")
assert(context.venv == temp .. "/project/.venv")
assert(context.executable == temp .. "/project/.venv/bin/python")
assert(context.env.VIRTUAL_ENV == context.venv)
assert(vim.env.VIRTUAL_ENV == inherited_env and vim.env.PATH == inherited_path, "resolution must not mutate Neovim")
assert(environment.find(temp .. "/outside") == nil)

-- Live state and subscriptions survive repeated reloads; autocommands do not multiply.
require("config.workflows").setup()
local runner = require "config.runner"
runner.state.last_command = "preserved"
require("config.reload").reload()
local function groups()
    local result = {}
    for _, name in ipairs({ "PythonRunner", "ConfigFolding", "HighlightYank" }) do
        result[name] = #api.nvim_get_autocmds({ group = name })
    end
    return result
end
local counts = groups()
local cheatsheet = require "features.cheatsheet"
local lsp = require "editor.lsp"
local sessions = require "editor.sessions"
require("config.reload").reload()
assert(vim.deep_equal(counts, groups()), "reload must not duplicate callbacks")
assert(
    require "editor.lsp" == lsp
        and require "editor.sessions" == sessions
        and require "features.cheatsheet" == cheatsheet,
    "central setup preserves stateful editor and feature module instances"
)
assert(require "config.runner" == runner and runner.state.last_command == "preserved")
-- FormatEnable! changes only the buffer override; global enable leaves it alone.
local spec = require "plugins.lsp.conform"
spec.init()
vim.cmd "FormatDisable!"
vim.cmd "FormatDisable"
vim.cmd "FormatEnable!"
assert(vim.g.disable_autoformat and not vim.b.disable_autoformat)
vim.cmd "FormatDisable!"
vim.cmd "FormatEnable"
assert(not vim.g.disable_autoformat and vim.b.disable_autoformat)
vim.cmd "FormatEnable!"

-- FilePost runs once for a real buffer and stays fired across editor reloads.
local fired, filetypes = 0, 0
api.nvim_create_autocmd("FileType", {
    callback = function()
        filetypes = filetypes + 1
    end,
})
api.nvim_create_autocmd("User", {
    pattern = "FilePost",
    callback = function()
        fired = fired + 1
    end,
})
api.nvim_buf_set_name(0, temp .. "/outside/test.py")
api.nvim_exec_autocmds("UIEnter", {})
vim.wait(20)
assert(fired == 1 and filetypes == 0, "FilePost must not replay FileType")
require("config.reload").reload()
api.nvim_exec_autocmds("BufReadPost", { buffer = 0 })
vim.wait(20)
assert(fired == 1)
-- Folding follows the buffer's capabilities in every window, including detach.
local source, first_win = api.nvim_get_current_buf(), api.nvim_get_current_win()
vim.cmd "vnew"
local other_win = api.nvim_get_current_win()
local get_clients = vim.lsp.get_clients
vim.lsp.get_clients = function(opts)
    return opts and opts.bufnr == source and { { id = 123 } } or {}
end
api.nvim_exec_autocmds("BufWinEnter", { buffer = source })
vim.wait(20)
assert(vim.wo[first_win].foldexpr == "v:lua.vim.lsp.foldexpr()")
assert(vim.wo[other_win].foldexpr == "v:lua.vim.treesitter.foldexpr()")
api.nvim_set_current_win(first_win)
vim.cmd.vsplit()
local shared_win = api.nvim_get_current_win()
vim.cmd.Reload()
assert(vim.wo[first_win].foldexpr == "v:lua.vim.lsp.foldexpr()")
assert(
    vim.wo[shared_win].foldexpr == "v:lua.vim.lsp.foldexpr()",
    "reload restores LSP folds in every existing source window"
)
assert(vim.wo[other_win].foldexpr == "v:lua.vim.treesitter.foldexpr()")
vim.lsp.get_clients = function()
    return {}
end
api.nvim_exec_autocmds("LspDetach", { buffer = source, data = { client_id = 123 } })
vim.wait(20)
assert(vim.wo[first_win].foldexpr == "v:lua.vim.treesitter.foldexpr()")
vim.lsp.get_clients = get_clients
api.nvim_win_close(shared_win, true)
api.nvim_win_close(other_win, true)

-- A large notebook on disk may display a tiny converted text buffer.
vim.fn.writefile({ string.rep("x", 1024 * 1024) }, temp .. "/outside/converted.ipynb")
api.nvim_buf_set_name(source, temp .. "/outside/converted.ipynb")
api.nvim_buf_set_lines(source, 0, -1, false, { "# Small converted notebook" })
api.nvim_exec_autocmds("BufReadPost", { buffer = source })
assert(not vim.b[source].large_file)
api.nvim_buf_set_lines(source, 0, -1, false, { string.rep("x", 1024 * 1024) })
api.nvim_exec_autocmds("BufReadPost", { buffer = source })
assert(vim.b[source].large_file and vim.wo.foldmethod == "manual")
vim.fn.delete(temp, "rf")
print "PASS: project context isolation, stateful reloads, format toggles, FilePost lifecycle"
