-- Run: nvim --headless -u NONE -i NONE -l tests/features/python-runner.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local runner = require "features.python"
runner.setup({ shell = "/bin/sh", auto_save = false, notify = false, clear_terminal = false })
runner.run_code [[value = "$HOME $(printf wrong) `printf wrong` 'quoted'"
print(value)]]
local result = vim.system({ "/bin/sh", "-c", runner.state.last_command }, { text = true }):wait()
assert(result.code == 0, result.stderr)
assert(result.stdout == "$HOME $(printf wrong) `printf wrong` 'quoted'\n", result.stdout)
local buf, job = runner.terminal.status().terminal_buf, runner.terminal.status().terminal_job
runner.toggle_terminal()
runner.toggle_terminal()
assert(
    runner.terminal.status().terminal_buf == buf and runner.terminal.status().terminal_job == job,
    "hidden terminal must reuse shell"
)
vim.fn.jobstop(job)
assert(vim.wait(1000, function()
    return runner.terminal.status().terminal_job == nil
end))
runner.run_code "print('restarted')"
assert(runner.terminal.status().terminal_job ~= job and api.nvim_buf_is_valid(runner.terminal.status().terminal_buf))
runner.close_terminal()
runner.close_terminal()
api.nvim_buf_set_lines(0, 0, -1, false, { "value = 42", "print(value)" })
api.nvim_buf_set_mark(0, "<", 1, 0, {})
api.nvim_buf_set_mark(0, ">", 2, #"print(value)" - 1, {})
runner.run_selection()
result = vim.system({ "/bin/sh", "-c", runner.state.last_command }, { text = true }):wait()
assert(result.code == 0 and result.stdout == "42\n", result.stderr)
runner.close_terminal()

runner.setup({ terminal = { position = "float" } })
runner.run_code "print('float')"
local float = runner.terminal.status()
assert(api.nvim_win_get_config(float.terminal_win).relative == "editor")
runner.toggle_terminal()
runner.toggle_terminal()
assert(runner.terminal.status().terminal_buf == float.terminal_buf)
assert(runner.terminal.status().terminal_job == float.terminal_job)
runner.close_terminal()
runner.setup({ terminal = { position = "vertical" } })
runner.run_code "print('last window')"
local terminal_win = runner.terminal.status().terminal_win
for _, win in ipairs(api.nvim_list_wins()) do
    if win ~= terminal_win then
        api.nvim_win_close(win, true)
    end
end
runner.toggle_terminal()
assert(api.nvim_get_current_buf() ~= runner.terminal.status().terminal_buf)
runner.close_terminal()

local temp = vim.fn.tempname() .. " project ' $literal"
vim.fn.mkdir(temp, "p")
temp = assert(vim.uv.fs_realpath(temp))
local path = temp .. "/script ' $literal.py"
vim.fn.writefile({ "print('file ok')" }, path)
runner.run_file(path)
result = vim.system({ "/bin/sh", "-c", runner.state.last_command }, { text = true }):wait()
assert(result.code == 0 and result.stdout == "file ok\n", result.stderr)
runner.close_terminal()

-- Project contexts must follow buffers without mutating the editor environment.
local inherited_env, inherited_path = vim.env.VIRTUAL_ENV, vim.env.PATH
local context = require "features.python.context"
require("config.python").setup()
local buffers = {}
for _, name in ipairs({ "a", "b" }) do
    local project = temp .. "/" .. name
    vim.fn.mkdir(project .. "/.venv/bin", "p")
    vim.fn.writefile({ "#!/bin/sh", "echo Python-test" }, project .. "/.venv/bin/python")
    vim.fn.setfperm(project .. "/.venv/bin/python", "rwx------")
    local b = api.nvim_create_buf(true, false)
    api.nvim_buf_set_name(b, project .. "/main.py")
    api.nvim_set_current_buf(b)
    assert(context.resolve(b).venv == project .. "/.venv")
    buffers[name] = b
end
api.nvim_set_current_buf(buffers.a)
assert(context.resolve(buffers.a).venv == temp .. "/a/.venv")
assert(vim.env.VIRTUAL_ENV == inherited_env and vim.env.PATH == inherited_path)
local opts = require("plugins.lsp.conform").opts
local b = api.nvim_get_current_buf()
vim.b[b].large_file = true
assert(opts.format_on_save(b) == nil)
vim.b[b].large_file = false
api.nvim_buf_set_lines(b, 0, -1, false, { string.rep("x", 1024 * 1024) })
assert(opts.format_on_save(b) == nil, "single-line large files must skip formatting")
api.nvim_buf_set_lines(b, 0, -1, false, { "print('small')" })
assert(opts.format_on_save(b) ~= nil)
vim.fn.delete(temp, "rf")
print "PASS: runner quoting, terminal reuse/restart, project environment switching, large-file formatting"

-- Project switching intentionally keeps hidden shells; release them before -l exits.
local terminal_jobs = {}
for _, channel in ipairs(vim.api.nvim_list_chans()) do
    if channel.mode == "terminal" then
        terminal_jobs[#terminal_jobs + 1] = channel.id
        vim.fn.jobstop(channel.id)
    end
end
vim.fn.jobwait(terminal_jobs, 5000)
