local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
dir = assert(vim.uv.fs_realpath(dir))
local function executable(path)
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    vim.fn.writefile({ "#!/bin/sh", "exit 0" }, path)
    vim.fn.setfperm(path, "rwx------")
end
for _, name in ipairs({ "python", "ruff" }) do
    executable(dir .. "/project/.venv/bin/" .. name)
end
executable(dir .. "/project/node_modules/.bin/biome")
executable(dir .. "/system/prettier")
vim.fn.exepath = function(name)
    return name == "prettier" and dir .. "/system/prettier" or ""
end
local stdpath = vim.fn.stdpath
vim.fn.stdpath = function(kind)
    return kind == "data" and dir .. "/data" or stdpath(kind)
end
vim.fn.mkdir(dir .. "/project/src", "p")
vim.cmd.edit(vim.fn.fnameescape(dir .. "/project/src/main.py"))
local tools = require "editor.tools"
tools.setup()
local found = {}
for _, item in ipairs(tools.plan()) do
    assert(not found[item.command], "commands are deduplicated")
    found[item.command] = item
end
assert(found.ruff.path == dir .. "/project/.venv/bin/ruff" and #found.ruff.roles > 1)
assert(found.biome.path == dir .. "/project/node_modules/.bin/biome")
assert(found.prettier.status == "available" and found.prettierd.status == "fallback")
assert(found.gofmt.status == "manual")
-- A rustup proxy counts only when its toolchain contains the component.
vim.fn.writefile({ "#!/bin/sh", '[ "$1 $2" = "which rustfmt" ]' }, dir .. "/rustup")
vim.fn.setfperm(dir .. "/rustup", "rwx------")
for _, name in ipairs({ "rustfmt", "rust-analyzer" }) do
    assert(vim.uv.fs_symlink(dir .. "/rustup", dir .. "/system/" .. name))
end
local exepath = vim.fn.exepath
vim.fn.exepath = function(name)
    return name:match "^rust" and dir .. "/system/" .. name or exepath(name)
end
assert(tools.executable({ command = "rustfmt" }) == dir .. "/system/rustfmt")
assert(not tools.executable({ command = "rust-analyzer" }), "a proxy without its component is unusable")
executable(dir .. "/data/mason/bin/rust-analyzer")
assert(select(2, tools.executable({ command = "rust-analyzer" })) == "Mason", "Mason replaces a dead proxy")
vim.fn.delete(dir .. "/data/mason/bin/rust-analyzer")
vim.fn.exepath = exepath
-- Exercise the same Conform setup and native RPC transport used in normal startup.
vim.opt.rtp:prepend(stdpath "data" .. "/lazy/conform.nvim")
local conform_spec = require "plugins.lsp.conform"
conform_spec.config(nil, vim.deepcopy(conform_spec.opts))
local conform = require "conform"
assert(conform.get_formatter_info("ruff_format", 0).command == found.ruff.path)
assert(conform.get_formatter_info("biome", 0).command == found.biome.path)
assert(not conform.get_formatter_info("biome", 0).available, "Biome requires project configuration")
local chains = conform_spec.opts.formatters_by_ft
conform_spec.opts.formatters_by_ft = { typescript = chains.typescript }
local function selected(command)
    for _, item in ipairs(tools.plan()) do
        if item.command == command then
            return item.selected
        end
    end
end
assert(selected "prettier", "an installed Biome without configuration must not hide the formatter fallback")
vim.fn.writefile({ "{}" }, dir .. "/project/biome.json")
assert(conform.get_formatter_info("biome", 0).available)
assert(not selected "prettier", "configured Biome satisfies the web formatter chain")
vim.fn.delete(dir .. "/project/biome.json")
conform_spec.opts.formatters_by_ft = chains
local rpc_start = vim.lsp.rpc.start
local launches = {}
vim.lsp.rpc.start = function(command, dispatchers, opts)
    launches[#launches + 1] = { command = command, dispatchers = dispatchers, opts = opts }
    return {}
end
local dispatchers = {}
local launch = tools.lsp_command("ruff", { "ruff", "server" })
launch(dispatchers, { root_dir = dir .. "/project", cmd_env = { TEST = "value" }, detached = false })
assert(vim.deep_equal(launches[1].command, { found.ruff.path, "server" }))
assert(launches[1].dispatchers == dispatchers and launches[1].opts.env.TEST == "value")
assert(launches[1].opts.cwd == dir .. "/project" and launches[1].opts.detached == false)
-- Selection happens per launch rather than capturing whichever buffer was current at setup.
executable(dir .. "/other/.venv/bin/python")
executable(dir .. "/other/.venv/bin/ruff")
launch(dispatchers, { root_dir = dir .. "/other" })
assert(launches[2].command[1] == dir .. "/other/.venv/bin/ruff")
local biome = dofile(root .. "/after/lsp/biome.lua")
biome.cmd(dispatchers, { root_dir = dir .. "/project" })
assert(vim.deep_equal(launches[3].command, { found.biome.path, "lsp-proxy" }))
vim.lsp.rpc.start = rpc_start
local registry_calls, callbacks, installed, messages = 0, {}, {}, {}
local refresh
vim.notify = function(message)
    messages[#messages + 1] = message
end
package.loaded["mason-registry"] = {
    refresh = function(callback)
        registry_calls = registry_calls + 1
        refresh = callback
    end,
    get_package = function(name)
        return {
            is_installed = function()
                return name == "clangd"
            end,
            is_installing = function()
                return name == "lua-language-server"
            end,
            install = function(_, _, callback)
                installed[name] = (installed[name] or 0) + 1
                callbacks[#callbacks + 1] = callback
            end,
        }
    end,
}
vim.cmd.ToolsInstall()
vim.cmd.ToolsInstall()
assert(registry_calls == 1, "concurrent install commands share one in-flight plan")
vim.cmd.enew()
refresh(true)
assert(
    not installed.ruff and not installed.biome and not installed.prettierd and not installed.prettier,
    "the captured project and available fallback prevent redundant installations"
)
assert(not installed.clangd and not installed["lua-language-server"])
assert(installed.stylua == 1 and installed.cmakelang == 1 and installed.rust_hdl == 1)
for _, callback in ipairs(callbacks) do
    callback(true)
end
vim.wait(20, function()
    return false
end)
vim.cmd.ToolsInstall()
assert(registry_calls == 2, "completed installs release the command")
refresh(false)
vim.wait(20, function()
    return false
end)
assert(messages[#messages]:find("failed", 1, true))
package.loaded["mason-registry"].refresh = function()
    error "registry unavailable"
end
vim.cmd.ToolsInstall()
package.loaded["mason-registry"].refresh = function(callback)
    registry_calls = registry_calls + 1
    callback(false)
end
vim.cmd.ToolsInstall()
assert(registry_calls == 3, "a synchronous registry failure releases the install command")
vim.fn.delete(dir, "rf")
print "PASS: tool inventory, deduplication, project executables, formatter fallbacks, captured context, and install lifecycle"
