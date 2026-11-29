local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local dir = vim.fn.tempname()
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
