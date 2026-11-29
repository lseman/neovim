local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.o.hidden = true
local api = vim.api
require("config.autocmds").setup()
require("editor.editing").setup()
require("config.keymaps").setup()
local temp = vim.fn.tempname()
vim.cmd.edit(vim.fn.fnameescape(temp .. "/new/sub/file.lua"))
api.nvim_buf_set_lines(0, 0, -1, false, { "saved" })
vim.cmd.write()
assert(vim.fn.readfile(temp .. "/new/sub/file.lua")[1] == "saved", "writing creates missing parent directories")
local source = api.nvim_get_current_buf()
vim.cmd "new"
vim.bo.filetype = "help"
local utility = api.nvim_get_current_buf()
assert(not vim.bo.buflisted)
local q = vim.fn.maparg("q", "n", false, true)
assert(q.buffer == 1 and q.rhs == "<cmd>close<CR>")
vim.cmd.normal "q"
assert(
    api.nvim_get_current_buf() == source and api.nvim_buf_is_valid(utility),
    "q closes the utility window without forcibly deleting its buffer"
)
vim.bo.filetype = "text"
vim.wo.wrap = true
api.nvim_buf_set_lines(0, 0, -1, false, { string.rep("long wrapped text ", 30), "second", "third", "fourth" })
api.nvim_win_set_cursor(0, { 1, 0 })
vim.cmd.normal "j"
assert(api.nvim_win_get_cursor(0)[1] == 1, "uncounted j moves by display line")
api.nvim_win_set_cursor(0, { 1, 0 })
vim.cmd.normal "2j"
assert(api.nvim_win_get_cursor(0)[1] == 3, "counted motions preserve physical-line semantics")
local jump
vim.diagnostic.jump = function(opts)
    jump = opts
end
vim.cmd.normal "]e"
assert(jump.severity == vim.diagnostic.severity.ERROR and jump.count == 1)
vim.cmd.normal "2[e"
assert(jump.count == -2)
-- Exercise actual quickfix/location commands rather than mocked functions.
local entries = {}
for line = 1, 4 do
    entries[#entries + 1] = { bufnr = source, lnum = line, col = 1, text = "entry" }
end
vim.fn.setqflist(entries)
vim.cmd.cfirst()
vim.cmd.normal "2]q"
assert(vim.fn.getqflist({ idx = 0 }).idx == 3, "quickfix respects counts")
vim.cmd.normal "[q"
assert(vim.fn.getqflist({ idx = 0 }).idx == 2)
vim.fn.setloclist(0, entries)
vim.cmd.lfirst()
vim.cmd.normal "2]l"
assert(vim.fn.getloclist(0, { idx = 0 }).idx == 3, "location navigation respects counts")
vim.cmd.normal "[l"
assert(vim.fn.getloclist(0, { idx = 0 }).idx == 2)

-- A clean current buffer must not hide unsaved work in another buffer.
local dirty = api.nvim_get_current_buf()
vim.cmd.enew()
local confirmed = false
local confirm = vim.fn.confirm
vim.fn.confirm = function()
    confirmed = true
    return 3
end
require("editor.actions").quit()
assert(
    vim.wait(100, function()
        return confirmed
    end),
    "quit checks hidden modified buffers"
)
vim.fn.confirm = confirm
vim.bo[dirty].modified = false
local count = #api.nvim_get_autocmds({ group = "EditorConveniences" })
require("editor.editing").setup()
assert(#api.nvim_get_autocmds({ group = "EditorConveniences" }) == count)
vim.fn.delete(temp, "rf")
print "PASS: automatic parent directories, safe utility closing, counted wrapped motions, error-only navigation, and idempotent setup"
