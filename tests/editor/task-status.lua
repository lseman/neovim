local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/lualine.nvim")
vim.notify = function() end
local temp = vim.fn.tempname()
vim.fn.mkdir(temp .. "/a", "p")
vim.fn.mkdir(temp .. "/b", "p")
vim.cmd.edit(temp .. "/a/main.py")
vim.t.project_root = temp .. "/a"
local win_a = vim.api.nvim_get_current_win()
local status = require "editor.statusline"
local tasks = require "editor.tasks"
require("plugins.ui.lualine").config()
assert(status.task() == "" and not tasks.running())
tasks.configure({ test = "exec sleep 10" })
assert(tasks.run_named "test")
assert(status.task() == "▶ test · 0s", "named task status did not appear immediately")
assert(
    vim.wait(2500, function()
        return status.task() == "▶ test · 1s"
    end, 10),
    "elapsed time did not update"
)
local before = status.task()
local get = require("editor.root").get
require("editor.root").get = function()
    error "statusline render must not discover roots"
end
local component = require("lualine").get_config().sections.lualine_x[3][1]
for _ = 1, 100 do
    assert(component({}, true) == before)
end
require("editor.root").get = get
status.setup()
tasks.setup()
assert(status.task() == before, "reload lost task status")
vim.cmd.tabnew(temp .. "/b/main.py")
vim.t.project_root = temp .. "/b"
vim.api.nvim_exec_autocmds("User", { pattern = "ProjectRootChanged" })
assert(status.task() == "", "task status leaked into another project")
vim.g.statusline_winid = win_a
assert(status.task() == before, "inactive project lost its status")
vim.g.statusline_winid = nil
assert(tasks.run "exec sleep 10")
assert(status.task():match "sleep 10", "shell task status missing")
tasks.stop()
assert(
    vim.wait(3000, function()
        return status.task() == ""
    end, 10),
    "cancelled task status was retained"
)
assert(tasks.running(), "cancelling one project cleared another project")
vim.cmd.tabprevious()
tasks.stop()
assert(vim.wait(3000, function()
    return not tasks.running() and status.task() == ""
end, 10))
assert(tasks.run "true")
assert(
    vim.wait(3000, function()
        return status.task() == "" and not tasks.running()
    end, 10),
    "completed task status was retained"
)
assert(tasks.run "exit 7")
assert(
    vim.wait(3000, function()
        return status.task() == "" and not tasks.running()
    end, 10),
    "failed task status was retained"
)
vim.fn.delete(temp, "rf")
print "PASS: task status, elapsed updates, cached Lualine rendering, reload, project isolation, and lifecycle cleanup"
