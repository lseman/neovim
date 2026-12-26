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
-- Output should become navigable while the process is still running.
assert(tasks.run("printf 'main.c:6:2: live\\n'; exec sleep 10", { errorformat = efm }))
assert(
    vim.wait(3000, function()
        local list = vim.fn.getqflist()
        return list[1] and list[1].lnum == 6
    end, 10),
    "output was buffered until exit"
)
assert(vim.fn.getqflist({ title = 0 }).title:match "running", "live status missing")
local live_id = vim.fn.getqflist({ id = 0 }).id
vim.fn.setqflist({}, " ", { title = "unrelated", items = { { text = "keep me" } } })
tasks.stop()
assert(vim.wait(3000, function()
    return vim.fn.getqflist({ id = live_id, title = 0 }).title:match "cancelled"
end, 10))
assert(vim.fn.getqflist({ title = 0 }).title == "unrelated", "task stole the current quickfix list")
vim.cmd.TaskOutput()
assert(vim.fn.getqflist({ id = 0 }).id == live_id and vim.bo.filetype == "qf")
vim.cmd.cclose()
vim.cmd.cnewer()
assert(vim.fn.getqflist({ title = 0 }).title == "unrelated", "TaskOutput lost quickfix history")

vim.fn.mkdir(project .. "/tests")
vim.fn.writefile({ "#!/bin/sh", "echo discovered" }, project .. "/tests/run")
assert(vim.fn.setfperm(project .. "/tests/run", "rwx------") == 1)
vim.fn.writefile({ '{"scripts":{"test:unit":"exit 1","bad;name":"exit 1"}}' }, project .. "/package.json")
local names = vim.fn.getcompletion("TaskRun ", "cmdline")
assert(vim.deep_equal(names, { "npm:test:unit", "tests/run" }), vim.inspect(names))
assert(tasks.run_named "tests/run")
finished()
assert(vim.fn.getqflist()[1].text == "discovered")
tasks.configure({ ["npm:test:unit"] = "echo override" })
assert(tasks.run_named "npm:test:unit")
finished()
assert(vim.fn.getqflist()[1].text == "override")
vim.fn.writefile({ "{" }, project .. "/package.json")
vim.fn.delete(project .. "/tests/run")
assert(not tasks.run_named "npm:missing", "malformed manifest should be ignored")

tasks.configure({
    test = { command = "printf 'main.c:8:2: named\\n'", errorformat = efm },
    build = "true",
})
assert(not tasks.run_named("test", { root = "/other-project" }), "named tasks leaked across roots")
assert(not tasks.run_named "missing")
assert(tasks.run_named "test")
finished()
assert(vim.fn.getqflist()[1].lnum == 8, "named task lost compiler settings")
local select = vim.ui.select
local choose
vim.ui.select = function(names, _, callback)
    assert(names[1] == "build" and names[2] == "test", "picker names are not sorted")
    choose = callback
end
tasks.pick()
vim.t.project_root = "/other-project"
choose "test"
finished()
assert(vim.fn.getqflist()[1].lnum == 8, "picker lost captured project definitions")
assert(vim.api.nvim_buf_get_name(vim.fn.getqflist()[1].bufnr) == project .. "/main.c")
vim.t.project_root = project
vim.ui.select = select
assert(
    vim.fn.getfperm(vim.fs.joinpath(vim.fn.stdpath "state", "tasks", vim.fn.sha256(project) .. ".json")) == "rw-------"
)
-- A fresh process reads the saved command and compiler settings without running it automatically.
local child = vim.fn.tempname() .. ".lua"
vim.fn.writefile({
    "vim.opt.rtp:prepend(" .. string.format("%q", root) .. ")",
    "vim.t.project_root = " .. string.format("%q", project),
    "vim.notify = function() end",
    "assert(require('editor.tasks').repeat_last())",
    "assert(vim.wait(5000, function() return vim.fn.getqflist({title=0}).title:match('exit 0') end, 10))",
    "assert(vim.fn.getqflist()[1].lnum == 8)",
}, child)
local result = vim.system({ vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-l", child }, { text = true })
    :wait()
assert(result.code == 0, "persistent repeat failed: " .. (result.stderr or ""))
vim.fn.delete(child)
vim.fn.writefile({ "build:", "VAR := value", ".PHONY: build", "test: build" }, project .. "/Makefile")
vim.fn.writefile({ "lint:", "var := 'x'", "deploy target:" }, project .. "/justfile")
vim.fn.writefile({}, project .. "/Cargo.toml")
vim.fn.writefile({}, project .. "/CMakeLists.txt")
vim.fn.writefile({}, project .. "/pyproject.toml")
local found = vim.fn.getcompletion("TaskRun ", "cmdline")
for _, task in ipairs({
    "make:build",
    "make:test",
    "just:lint",
    "cargo:check",
    "cmake:configure",
    "cmake:build",
    "cmake:test",
    "python:ty:check",
    "python:pytest",
    "python:ruff:check",
}) do
    assert(vim.tbl_contains(found, task), vim.inspect(found))
end
for _, task in ipairs({ "just:deploy", "just:var", "make:VAR", "make:.PHONY" }) do
    assert(not vim.tbl_contains(found, task))
end
vim.ui.select = function(items, opts, callback)
    assert(#items > 1 and opts.format_item(items[1]):find("named", 1, true))
    assert(items[1].command ~= items[2].command, "history must deduplicate repeated commands")
    choose = function()
        callback(items[1])
    end
end
vim.cmd.TaskHistory()
vim.t.project_root = "/other-project"
choose()
finished()
assert(vim.fn.getqflist()[1].lnum == 8)
assert(vim.api.nvim_buf_get_name(vim.fn.getqflist()[1].bufnr) == project .. "/main.c")
vim.ui.select = select
vim.fn.delete(project, "rf")
print "PASS: project tasks, live output, named tasks, persistent repeat, isolation, and cancellation"
