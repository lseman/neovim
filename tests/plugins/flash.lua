local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/flash.nvim")
local spec = require "plugins.editor.flash"
require("flash").setup(spec.opts)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "alpha", "beta", "alpha" })
vim.api.nvim_win_set_cursor(0, { 2, 0 })
local escape = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
for _, key in ipairs({ "?", "/" }) do
    vim.v.errmsg = ""
    vim.api.nvim_feedkeys(key .. "alpha" .. escape, "xt", false)
    assert(vim.v.errmsg == "", vim.v.errmsg)
    assert(require("flash.plugins.search").state == nil, "native search must not start Flash")
end
for _, key in ipairs(spec.keys) do
    assert(key[1] ~= "<c-s>", "the command-line toggle would reenable the incompatible integration")
end
print "PASS: forward/backward native search does not invoke Flash's internal incsearch hooks"
