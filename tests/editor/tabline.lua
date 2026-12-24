local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local path = vim.fn.stdpath "data" .. "/lazy/lualine.nvim"
assert(vim.fn.isdirectory(path) == 1, "Install lualine.nvim before running this test")
vim.opt.rtp:prepend(path)
vim.o.hidden = true
local api = vim.api
local buffers = require "editor.buffers.tabs"
buffers.setup()
local first = api.nvim_get_current_tabpage()
api.nvim_buf_set_name(0, "/tmp/tabline-first.lua")
local first_name = api.nvim_buf_get_name(0)
vim.cmd "tabnew /tmp/tabline-second.lua"
local second = api.nvim_get_current_tabpage()
require("plugins.ui.lualine").config()
local opts = require("lualine").get_config().tabline.lualine_a[1]
local component = opts[1](vim.tbl_extend("force", opts, {
    self = { section = "a" },
    component_separators = { left = "", right = "" },
    section_separators = { left = "", right = "" },
    icons_enabled = false,
}))
local items = component:buffers()
assert(#items == 1 and items[1].bufnr == api.nvim_get_current_buf())
assert(component:update_status():find "tabline%-second.lua")
api.nvim_set_current_tabpage(first)
items = component:buffers()
assert(#items == 1 and items[1].bufnr == api.nvim_get_current_buf())
local text = component:update_status()
assert(text:find "tabline%-first.lua" and not text:find "tabline%-second.lua")
vim.cmd "enew"
api.nvim_buf_set_name(0, "/tmp/tabline-another.lua")
component:buffers()
vim.cmd "LualineBuffersJump 1"
assert(api.nvim_buf_get_name(0) == first_name, "Lualine positional jumps use tab-local order")
assert(api.nvim_tabpage_is_valid(second))
print "PASS: real Lualine rendering, tab-local lists, clickable buffer IDs, and positional jumps"
