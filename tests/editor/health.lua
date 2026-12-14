local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
dir = assert(vim.uv.fs_realpath(dir))
local function executable(path)
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    vim.fn.writefile({ "#!/bin/sh", "exit 0" }, path)
    vim.fn.setfperm(path, "rwx------")
end
for _, name in ipairs({ "python", "python3", "ty", "ruff", "jupyter" }) do
    executable(dir .. "/project/.venv/bin/" .. name)
end
executable(dir .. "/project/node_modules/.bin/biome")
executable(dir .. "/data/mason/bin/stylua")
local stdpath = vim.fn.stdpath
vim.fn.stdpath = function(kind)
    return kind == "data" and dir .. "/data" or stdpath(kind)
end
vim.fn.exepath = function()
    return ""
end
vim.fn.mkdir(dir .. "/project/src", "p")
vim.cmd.edit(vim.fn.fnameescape(dir .. "/project/src/main.py"))
local source = vim.api.nvim_get_current_buf()
local inventory = require("editor.tools").plan(source)
local rows = {}
for _, kind in ipairs({ "start", "ok", "warn", "error", "info" }) do
    vim.health[kind] = function(message)
        rows[#rows + 1] = { kind, message }
    end
end
local function has(kind, text)
    for _, row in ipairs(rows) do
        if row[1] == kind and row[2]:find(text, 1, true) then
            return true
        end
    end
    return false
end
require("config.commands").setup()
vim.cmd.ConfigHealth()
assert(
    vim.wait(1000, function()
        return has("info", "Project Python:")
    end),
    "native health report finishes"
)
assert(vim.api.nvim_buf_get_name(0) == "health://")
for _, tool in ipairs(inventory) do
    if tool.path then
        assert(has("ok", tool.command .. ": " .. tool.path), "health must agree with the source buffer's inventory")
        assert(not has("warn", tool.command .. ": missing"))
    end
end
assert(has("ok", "Jupyter kernelspec management: " .. dir .. "/project/.venv/bin/jupyter"), vim.inspect(rows))
assert(has("info", "Project Python: " .. dir .. "/project/.venv/bin/python3"))
assert(has("warn", "gofmt: install its system toolchain"))
assert(has("info", "prettier: optional fallback is not installed"))
assert(has("warn", "prettierd: missing; run :ToolsInstall"))
vim.fn.delete(dir, "rf")
print "PASS: native ConfigHealth preserves project context and shares project/Mason availability and fallback/manual diagnostics"
