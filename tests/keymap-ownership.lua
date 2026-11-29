-- Run: nvim --headless -u NONE -i NONE -l tests/keymap-ownership.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
vim.g.mapleader = " "
require("config.keymaps").setup()
local globals = vim.api.nvim_get_keymap "n"
local quit
for _, map in ipairs(globals) do
    if map.lhs == " qq" then
        quit = map
    end
end
assert(quit and quit.rhs == "<Cmd>confirm q<CR>")
local group_count = 0
package.loaded["which-key"] = {
    setup = function() end,
    add = function(groups)
        for _, group in ipairs(groups) do
            assert(group.group and group[2] == nil, "Which-key must declare groups, not actions")
            group_count = group_count + 1
        end
    end,
}
local spec = require "plugins.ui.which-key"
spec.config(nil, spec.opts)
assert(group_count > 0)
local kulala = require "plugins.editor.kulala"
local snacks = require "plugins.ui.snacks"
local http = { ["<leader>kr"] = true, ["<leader>ka"] = true, ["<leader>kR"] = true }
for _, map in ipairs(snacks.keys) do
    assert(not http[map[1]], "HTTP mappings belong to Kulala")
end
for _, map in ipairs(kulala.keys) do
    http[map[1]] = nil
end
assert(next(http) == nil)
local quarto = require "plugins.notebooks.quarto"
local local_quit
for _, map in ipairs(quarto.keys) do
    if map[1] == "<leader>qq" then
        local_quit = map
    end
end
assert(local_quit and vim.tbl_contains(local_quit.ft, "quarto"), "Quarto close-preview must be buffer-local")
-- Neotest owns the old new-tab shortcut after integrating upstream.
assert(vim.fn.maparg(" tn", "n") == "", "global mappings must not shadow Neotest next-test")
local neotest = require "plugins.editor.neotest"
local called = {}
package.loaded.neotest = {
    run = {
        run_last = function()
            called.last = true
        end,
        run = function(opts)
            called.strategy = opts.strategy
        end,
    },
    jump = {
        next = function()
            called.next = true
        end,
    },
}
for _, binding in ipairs(neotest.keys) do
    if binding[1] == "<leader>tr" or binding[1] == "<leader>tn" or binding[1] == "<leader>td" then
        binding[2]()
    end
end
assert(called.last and called.next and called.strategy == "dap", "Neotest actions use supported runner interfaces")
print "PASS: global quit, local Quarto preview, group-only Which-key, single HTTP mapping owner"
