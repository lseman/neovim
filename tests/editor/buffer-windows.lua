local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local policy = require "editor.buffers"
policy.large_file_bytes = 100
vim.treesitter.stop = function() end
vim.o.hidden = true
local large = api.nvim_get_current_buf()
api.nvim_buf_set_lines(large, 0, -1, false, { string.rep("x", 110) })
vim.wo.foldmethod = "expr"
policy.setup()
assert(vim.wo.foldmethod == "manual")
local small = api.nvim_create_buf(true, false)
api.nvim_set_current_buf(small)
assert(vim.wo.foldmethod == "expr", "a new buffer must not inherit restricted folding")
api.nvim_set_current_buf(large)
assert(vim.wo.foldmethod == "manual")
vim.cmd.vsplit()
local second = api.nvim_get_current_win()
api.nvim_set_current_buf(small)
assert(vim.wo.foldmethod == "expr", "a split inherits the original method, not the resource guard")
vim.wo.foldmethod = "marker"
api.nvim_set_current_buf(large)
assert(vim.wo.foldmethod == "manual")
api.nvim_set_current_buf(small)
assert(vim.wo.foldmethod == "marker", "each window restores its own saved folding")
vim.wo.foldmethod = "syntax"
api.nvim_set_current_buf(large)
assert(vim.wo.foldmethod == "manual")
vim.wo.foldmethod = "indent"
api.nvim_set_current_buf(small)
assert(vim.wo.foldmethod == "syntax", "leaving respects the destination buffer's own folding")
-- The policy releases ownership without rewriting a user-selected method.
api.nvim_set_current_buf(large)
api.nvim_buf_set_lines(large, 0, -1, false, { "small" })
vim.wo.foldmethod = "indent"
policy.refresh(large)
assert(vim.wo.foldmethod == "indent", "recovery preserves user overrides")
api.nvim_win_close(second, true)
api.nvim_buf_set_lines(large, 0, -1, false, { "small" })
policy.refresh(large)
assert(vim.wo.foldmethod == "expr", "remaining windows recover their original folding")
policy.setup()
assert(vim.wo.foldmethod == "expr")
-- Neovim remembers window options for hidden buffers too.
api.nvim_buf_set_lines(large, 0, -1, false, { string.rep("x", 110) })
policy.refresh(large)
api.nvim_set_current_buf(small)
api.nvim_buf_set_lines(large, 0, -1, false, { "small while hidden" })
policy.refresh(large)
api.nvim_set_current_buf(large)
assert(vim.wo.foldmethod == "expr", "hidden recovery restores folding when the buffer returns")
print "PASS: buffer switches, independent split folding, user overrides, closed-window cleanup, and recovery"
