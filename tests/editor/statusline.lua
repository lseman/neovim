local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/lualine.nvim")
local api = vim.api
vim.o.hidden = true
vim.env.VIRTUAL_ENV, vim.env.CONDA_DEFAULT_ENV, vim.env.CONDA_PREFIX = nil, nil, nil
local temp = vim.fn.tempname()
for _, path in ipairs({ "/a/.venv/bin", "/b/env/bin" }) do
    vim.fn.mkdir(temp .. path, "p")
    vim.fn.writefile({ "#!/bin/sh", "exit 0" }, temp .. path .. "/python")
    vim.fn.setfperm(temp .. path .. "/python", "rwx------")
end
local find = require("features.python.environment").find
local discoveries, copies, queries = 0, 0, 0
require("features.python.environment").find = function(dir)
    discoveries = discoveries + 1
    return find(dir)
end
local environ = vim.fn.environ
vim.fn.environ = function()
    copies = copies + 1
    return environ()
end
local status = require "editor.statusline"
status.setup()
vim.cmd.edit(temp .. "/a/main.py")
local a, win_a = api.nvim_get_current_buf(), api.nvim_get_current_win()
vim.cmd.vnew(temp .. "/b/main.py")
local b = api.nvim_get_current_buf()
vim.wait(30)
assert(status.environment(a) == " .venv" and status.environment(b) == " env")
assert(
    status.kernel(a) == "" and not package.loaded["molten.status"],
    "status rendering must not start the Python host"
)

assert(vim.fn.exists "*MoltenStatusLineKernels" == 0, "remote functions may be registered lazily")
local kernels, initialized = { [a] = "python-a" }, true
package.loaded["molten.status"] = {
    kernels = function()
        queries = queries + 1
        return kernels[api.nvim_get_current_buf()] or ""
    end,
    initialized = function()
        queries = queries + 1
        return initialized and "Molten" or ""
    end,
}
api.nvim_exec_autocmds("User", { pattern = "MoltenKernelReady", data = { kernel_id = "python-a" } })
vim.wait(30)
assert(status.kernel(a) == "󱓞 python-a" and status.kernel(b) == "󱓞 Molten")
assert(api.nvim_get_current_buf() == b, "cache updates preserve the active buffer")
local reads, rpcs = discoveries, queries
for _ = 1, 500 do
    status.environment(a)
    status.environment(b)
    status.kernel(a)
    status.kernel(b)
end
assert(
    discoveries == reads and queries == rpcs and copies == 0,
    "redraws must do no discovery, environment copying, or Python RPC"
)
vim.g.statusline_winid = win_a
assert(
    status.environment() == " .venv" and require("config.env").status() == " .venv",
    "inactive windows use their own cached environment"
)
vim.g.statusline_winid = nil

local before = discoveries
for _ = 1, 20 do
    status.refresh(b, { environment = true })
end
vim.wait(30)
assert(discoveries == before + 1, "duplicate refresh requests are coalesced")
assert(queries == rpcs)
kernels[b] = "shared-python"
api.nvim_exec_autocmds("User", { pattern = "MoltenBufferAttached", data = { kernel_id = "shared-python" } })
vim.wait(30)
assert(status.kernel(b) == "󱓞 shared-python", "sharing a kernel refreshes the attached buffer")
vim.fn.delete(temp .. "/a/.venv", "rf")
api.nvim_exec_autocmds("FocusGained", {})
vim.wait(30)
assert(status.environment(a) == "", "returning from an external tool refreshes changed environments")
api.nvim_buf_set_name(b, temp .. "/a/renamed.py")
vim.wait(30)
assert(status.environment(b) == "", "renaming a buffer refreshes project discovery")
kernels, initialized = {}, false
api.nvim_exec_autocmds("User", { pattern = "MoltenDeinitPost" })
vim.wait(30)
assert(status.kernel(a) == "" and status.kernel(b) == "", "deinitialization clears visible and inactive kernel labels")

vim.cmd.enew()
vim.cmd.lcd(temp .. "/b")
vim.wait(30)
assert(status.environment() == " env", "unnamed buffers follow directory changes")
vim.b.python_project_context = { venv = temp .. "/a/.venv" }
status.refresh()
vim.wait(30)
assert(status.environment() == " .venv", "terminal execution context takes precedence over the editor directory")
local count = #api.nvim_get_autocmds({ group = "StatuslineCache" })
status.setup()
assert(#api.nvim_get_autocmds({ group = "StatuslineCache" }) == count)
assert(require "editor.statusline" == status)
local deleted = api.nvim_create_buf(true, false)
status.refresh(deleted)
api.nvim_buf_delete(deleted, { force = true })
vim.wait(30)
assert(status.environment(deleted) == "")

require("plugins.ui.lualine").config()
vim.wait(30)
local config = require("lualine").get_config()
reads, rpcs = discoveries, queries
for _ = 1, 100 do
    assert(config.sections.lualine_x[1][1]({}, true) == " .venv")
    assert(config.sections.lualine_x[2][1]({}, true) == "")
end
assert(
    discoveries == reads and queries == rpcs and copies == 0,
    "Lualine callbacks use cached strings even when passed component arguments"
)
vim.fn.delete(temp, "rf")
print "PASS: cached environment/kernel labels, zero redraw discovery/RPC, inactive windows, coalescing, refresh events, reload-safe setup, real Lualine callbacks"
