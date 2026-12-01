-- Run: nvim --headless -u NONE -i NONE -l tests/plugins/editor-actions.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
vim.g.mapleader = " "

local calls = {}
package.loaded.gitsigns = setmetatable({
    nav_hunk = function(direction, opts)
        calls[#calls + 1] = { direction, opts.count }
    end,
}, {
    __index = function()
        return function() end
    end,
})
local spec = require "plugins.git.gitsigns"
local lines = {}
for i = 1, 30 do
    lines[i] = "line " .. i
end
api.nvim_buf_set_lines(0, 0, -1, false, lines)
local original = api.nvim_get_current_buf()
spec.opts.on_attach(original)
local function keys(input)
    api.nvim_feedkeys(vim.keycode(input), "xt", false)
end
keys "3]c"
keys "2[c"
vim.wait(50)
assert(vim.deep_equal(calls, { { "next", 3 }, { "prev", 2 } }), "hunk navigation preserves counts")

-- In a real diff window, returned keys must execute Neovim's native motions.
vim.cmd "vnew"
lines[5], lines[20] = "changed five", "changed twenty"
api.nvim_buf_set_lines(0, 0, -1, false, lines)
local changed = api.nvim_get_current_buf()
vim.cmd "diffthis"
vim.cmd.wincmd "p"
vim.cmd "diffthis | diffupdate"
api.nvim_win_set_cursor(0, { 1, 0 })
keys "]c"
assert(api.nvim_win_get_cursor(0)[1] == 5, "next change uses native diff motion")
keys "]c"
assert(api.nvim_win_get_cursor(0)[1] == 20, "next diff hunk")
keys "[c"
assert(api.nvim_win_get_cursor(0)[1] == 5, "previous change uses native diff motion")
vim.wait(20)
assert(#calls == 2, "native diff navigation must not call Gitsigns")
vim.cmd "diffoff! | only!"
api.nvim_set_current_buf(changed)
vim.bo.filetype = "notebook"
vim.b.notebook_view = changed
api.nvim_buf_set_lines(0, 0, -1, false, { "# %%", "print(1)" })
spec.opts.on_attach(changed)
assert(vim.fn.maparg("]c", "n") == "", "notebook cell navigation must remain available")

-- Verify refresh against the installed plugin API, including the disabled state.
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/nvim-treesitter-context")
local context_spec = require "plugins.editor.treesitter-context"
local ctx = require "treesitter-context"
local opts = vim.deepcopy(context_spec.opts)
opts.enable = false
context_spec.config(nil, opts)
vim.cmd.TSContextRefresh()
assert(not ctx.enabled(), "refresh must not enable disabled context")
local enable, refreshed = ctx.enable, 0
ctx.enable = function()
    refreshed = refreshed + 1
    return enable()
end
ctx.enable()
local count = #api.nvim_get_autocmds({ group = "treesitter_context_update" })
vim.cmd.CtxRefresh()
assert(ctx.enabled() and refreshed == 2, "refresh rebuilds enabled context using the real API")
assert(#api.nvim_get_autocmds({ group = "treesitter_context_update" }) == count, "refresh does not duplicate hooks")
ctx.disable()
print "PASS: counted Git navigation, real native diff motions, notebook exclusions, and real context refresh API"
