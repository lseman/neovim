local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/snacks.nvim")
vim.o.hidden = true
vim.o.showtabline = 0
local api = vim.api
local buffers = require "editor.buffers.tabs"
buffers.setup()
local source = require "plugins.ui.snacks"
require("snacks").setup({ picker = { enabled = true, sources = { buffers = source.opts.picker.sources.buffers } } })
local function open(name)
    vim.cmd.enew()
    api.nvim_buf_set_name(0, "/tmp/tab-picker-" .. name .. ".lua")
    return api.nvim_get_current_buf()
end
local first = api.nvim_get_current_tabpage()
local a, b = open "a", open "b"
vim.cmd "tabnew"
local second = api.nvim_get_current_tabpage()
local c = open "c"
local function expect(picker, wanted)
    assert(
        vim.wait(3000, function()
            return #picker:items() == #wanted
        end),
        "unexpected picker item count"
    )
    local actual = vim.tbl_map(function(item)
        return item.buf
    end, picker:items())
    table.sort(actual)
    table.sort(wanted)
    assert(vim.deep_equal(actual, wanted), vim.inspect(actual))
    picker:close()
    vim.wait(20)
end
expect(Snacks.picker.buffers(), { c })
api.nvim_set_current_tabpage(first)
expect(Snacks.picker.buffers(), { a, b })
for _, key in ipairs(source.keys) do
    if key[1] == "<leader>bB" then
        key[2]()
    end
end
local all = Snacks.picker.get({ source = "buffers" })[1]
assert(all, "All buffers shortcut opens a picker")
expect(all, { a, b, c })
assert(api.nvim_tabpage_is_valid(second))
print "PASS: real Snacks picker follows the source tab, and All Buffers overrides tab filtering"
