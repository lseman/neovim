local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.o.hidden = true
vim.g.mapleader = " "
local api = vim.api
local buffers = require "editor.buffers.tabs"
buffers.setup()
local temp = vim.fn.tempname()
vim.fn.mkdir(temp, "p")
local function open(name)
    vim.cmd.edit(vim.fn.fnameescape(temp .. "/" .. name))
    return api.nvim_get_current_buf()
end
local first = api.nvim_get_current_tabpage()
local a, b = open "a.lua", open "b.lua"
assert(vim.deep_equal(buffers.list(), { a, b }), "first tab tracks visits in stable order")
vim.cmd "tabnew"
local second = api.nvim_get_current_tabpage()
local c, d = open "c.lua", open "d.lua"
assert(vim.deep_equal(buffers.list(), { c, d }), "new tabs start without the previous tab's buffers")
assert(vim.deep_equal(buffers.list(first), { a, b }))
buffers.cycle(1)
assert(api.nvim_get_current_buf() == c)
buffers.cycle(-1)
assert(api.nvim_get_current_buf() == d)
buffers.go(1)
assert(api.nvim_get_current_buf() == c)
api.nvim_set_current_tabpage(first)
buffers.cycle(1)
assert(api.nvim_get_current_buf() == a, "navigation never enters another tab's private buffers")

-- Merely creating or loading a buffer is not a visit in this tab.
local unvisited = api.nvim_create_buf(true, false)
api.nvim_buf_set_name(unvisited, temp .. "/unvisited.lua")
assert(not vim.tbl_contains(buffers.list(), unvisited))
vim.cmd "tab split"
local cloned = api.nvim_get_current_tabpage()
assert(vim.deep_equal(buffers.list(), { a }), "tab split shares only the visible source buffer")
vim.cmd "tabclose"
assert(not api.nvim_tabpage_is_valid(cloned))

api.nvim_set_current_tabpage(second)
api.nvim_set_current_buf(a)
api.nvim_buf_set_lines(a, 0, -1, false, { "unsaved shared changes" })
assert(vim.tbl_contains(buffers.list(second), a))
api.nvim_set_current_tabpage(first)
assert(buffers.close(a), "closing a shared modified buffer detaches it without losing its contents")
assert(api.nvim_buf_is_valid(a) and vim.bo[a].modified)
assert(not vim.tbl_contains(buffers.list(first), a) and vim.tbl_contains(buffers.list(second), a))
assert(api.nvim_get_current_buf() == b)
assert(not buffers.close(a, second), "the last owning tab must protect unsaved changes")
api.nvim_buf_set_lines(b, 0, -1, false, { "private unsaved changes" })
assert(not buffers.close(b) and vim.tbl_contains(buffers.list(), b))
vim.bo[b].modified = false

-- Split layouts stay intact when closing a buffer shown in multiple windows.
vim.cmd "split"
local wins = api.nvim_tabpage_list_wins(first)
assert(buffers.close(b))
assert(#api.nvim_tabpage_list_wins(first) == #wins)
assert(not api.nvim_buf_is_valid(b) or not vim.bo[b].buflisted)
local placeholder = api.nvim_get_current_buf()
assert(api.nvim_buf_get_name(placeholder) == "" and vim.bo[placeholder].buftype == "")
vim.cmd "only"
local e = open "e.lua"
local f = open "f.lua"
buffers.close_others()
assert(vim.deep_equal(buffers.list(), { f }))
assert(api.nvim_buf_is_valid(c) and api.nvim_buf_is_valid(d), "close others does not affect another tab")

local special = api.nvim_create_buf(false, true)
api.nvim_set_current_buf(special)
assert(not vim.tbl_contains(buffers.list(), special), "utility buffers stay outside the navigation list")
api.nvim_set_current_buf(f)
local saved = buffers.list()
require("config.reload").reload()
assert(vim.deep_equal(saved, buffers.list()), "reload preserves tab membership")
local autocmds = #api.nvim_get_autocmds({ group = "TabBuffers" })
buffers.setup()
assert(#api.nvim_get_autocmds({ group = "TabBuffers" }) == autocmds)

-- Source configuration is constructed once, but filters follow each picker window.
local options = require("plugins.ui.snacks").opts.picker.sources.buffers
local filter = { current_win = api.nvim_get_current_win() }
assert(options.filter.filter({ buf = f }, filter) and not options.filter.filter({ buf = c }, filter))
api.nvim_set_current_tabpage(second)
filter = { current_win = api.nvim_get_current_win() }
assert(options.filter.filter({ buf = c }, filter) and not options.filter.filter({ buf = f }, filter))
local refreshed = false
options.actions.bufdelete({
    preview = { reset = function() end },
    filter = function()
        return filter
    end,
    selected = function()
        return { { buf = c } }
    end,
    refresh = function()
        refreshed = true
    end,
})
assert(refreshed and not vim.tbl_contains(buffers.list(), c))
vim.bo[a].modified = false
api.nvim_buf_delete(a, { force = true })
assert(not vim.tbl_contains(buffers.list(second), a), "global deletion clears every tab's membership")
if api.nvim_tabpage_is_valid(second) then
    api.nvim_set_current_tabpage(second)
    vim.cmd "tabclose"
end
assert(vim.deep_equal(buffers.list(second), {}), "closed tabs cannot expose stale memberships")
assert(vim.tbl_contains(buffers.list(first), f))
vim.fn.delete(temp, "rf")
print "PASS: tab-local visits/navigation, new/cloned tabs, shared/modified close, splits, close others, utility buffers, reload, picker filtering/deletion"
