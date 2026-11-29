local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.o.hidden = true
local api = vim.api
local terminal = require "editor.terminal"
terminal.setup({
    shell = "/bin/sh",
    clear_terminal = false,
    focus_terminal = false,
    terminal = { position = "horizontal" },
})
local source = api.nvim_get_current_win()
terminal.send "echo lifecycle"
assert(api.nvim_get_current_win() == source, "background execution preserves the source window")
local running = terminal.status()
assert(
    vim.wait(1000, function()
        return table.concat(api.nvim_buf_get_lines(running.terminal_buf, 0, -1, false), "\n"):find("lifecycle", 1, true)
            ~= nil
    end),
    "terminal receives the submitted command"
)
assert(running.terminal_win ~= source and api.nvim_win_is_valid(running.terminal_win))
local editing = api.nvim_create_buf(true, false)
api.nvim_buf_set_lines(editing, 0, -1, false, { "unsaved work" })
api.nvim_win_set_buf(running.terminal_win, editing)
terminal.toggle()
assert(api.nvim_win_is_valid(running.terminal_win), "a reused terminal window remains open")
assert(api.nvim_win_get_buf(running.terminal_win) == editing, "toggle never replaces regular editing")
assert(terminal.status().terminal_job == running.terminal_job, "the hidden shell is reused")
terminal.close()

assert(api.nvim_win_is_valid(running.terminal_win) and vim.bo[editing].modified)
api.nvim_buf_delete(editing, { force = true })
print "PASS: background terminal focus, window reuse, hidden shell lifecycle, and unsaved work preservation"

vim.cmd "qa!"
