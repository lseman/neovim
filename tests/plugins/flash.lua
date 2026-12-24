-- Loading Flash alone does not exercise its native search-state bindings.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/flash.nvim")
require("flash").setup(require("plugins.editor.flash").opts)
local api = vim.api
api.nvim_buf_set_lines(0, 0, -1, false, { "abc def ghi", "next" })
local function motion(keys, row, col)
    assert(vim.fn.maparg(keys:sub(1, 1), "n") ~= "", "Flash motion missing")
    api.nvim_feedkeys(keys, "xt", false)
    assert(vim.v.errmsg == "", vim.v.errmsg)
    assert(vim.deep_equal(api.nvim_win_get_cursor(0), { row, col }), "Wrong position after " .. keys)
end
motion("fd", 1, 4)
motion("ti", 1, 9)
motion("Fd", 1, 4)
motion("Tb", 1, 2)
motion("fx", 2, 2)
print "PASS: Flash character motions in both directions and across lines"
