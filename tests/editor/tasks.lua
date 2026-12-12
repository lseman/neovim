local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local tasks = require "editor.tasks"
local project = vim.fn.tempname() .. " task project"
vim.fn.mkdir(project, "p")
project = assert(vim.uv.fs_realpath(project))
vim.cmd.cd(project)
vim.t.project_root = project
vim.cmd.edit(vim.fs.joinpath(project, "main.c"))
local efm = "%f:%l:%c: %m"
vim.notify = function() end
local function finished()
    assert(
        vim.wait(5000, function()
            return vim.fn.getqflist({ title = 0 }).title:match "%(exit %d+%)$" ~= nil
        end, 10),
        "task did not finish"
    )
end
assert(tasks.run("printf 'main.c:3:2: broken\\n'", { errorformat = efm }))
-- Changing cwd while a job runs must not change diagnostic paths.
vim.cmd.cd "/tmp"
local cwd = vim.fn.getcwd()
finished()
assert(vim.fn.getcwd() == cwd, "completion changed the working directory")
local items = vim.fn.getqflist()
local diagnostic
for _, item in ipairs(items) do
    if item.valid == 1 then
        diagnostic = item
    end
end
assert(diagnostic and diagnostic.lnum == 3 and diagnostic.col == 2)
assert(
    vim.api.nvim_buf_get_name(diagnostic.bufnr) == project .. "/main.c",
    "wrong diagnostic root: " .. vim.api.nvim_buf_get_name(diagnostic.bufnr)
)
tasks.setup()
tasks.setup()
assert(tasks.repeat_last(), "repeat history lost")
finished()
assert(tasks.run "exec sleep 10")
assert(not tasks.run "true", "must reject overlapping project tasks")
tasks.setup() -- Reload must retain the active job.
tasks.stop()
assert(
    vim.wait(5000, function()
        return vim.fn.getqflist({ title = 0 }).title:match "cancelled" ~= nil
    end, 10),
    "cancel did not complete"
)
assert(tasks.run("printf 'main.c:4:2: failure\\n' >&2; exit 7", { errorformat = efm }))
finished()
assert(vim.fn.getqflist({ title = 0 }).title:match "exit 7", "failed exit code lost")
assert(vim.fn.getqflist()[1].lnum == 4, "stderr diagnostic lost")
vim.fn.delete(project, "rf")
print "PASS: project task paths, repeat, setup, overlap, and cancellation"
