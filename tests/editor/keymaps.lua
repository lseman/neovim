-- Run: nvim --headless -u NONE -i NONE -l tests/editor/keymaps.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.g.mapleader = " "
local builtin = {}
for _, map in ipairs(vim.api.nvim_get_keymap "n") do
    builtin[map.lhs] = map.desc or map.rhs or ""
end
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
    assert(not vim.startswith(map[1], "<leader>q"), "<leader>q is reserved for quitting")
    if map[1] == "<leader>Qq" then
        local_quit = map
    end
end
assert(local_quit and vim.tbl_contains(local_quit.ft, "quarto"), "Quarto close-preview must be buffer-local")
assert(vim.fn.maparg(" tn", "n") == "<Cmd>tabnew<CR>", "new-tab shortcut is restored")

for _, map in ipairs(vim.api.nvim_get_keymap "n") do
    if vim.startswith(map.lhs, " q") then
        assert(map.lhs == " qq" or map.lhs == " qQ", map.lhs .. ": <leader>q is reserved for quitting")
    end
end

-- A plugin key and a global mapping on the same lhs silently shadow each other.
local function normalized(lhs)
    return vim.keycode((lhs:gsub("<[Ll]eader>", vim.g.mapleader)))
end
local owned = {}
for _, map in ipairs(vim.api.nvim_get_keymap "n") do
    local desc = map.desc or map.rhs or ""
    -- Plugins may replace Neovim's default mappings, but not the config's own.
    if builtin[map.lhs] ~= desc then
        owned[vim.keycode(map.lhs)] = desc
    end
end
local plugin_root = root .. "/lua/plugins/"
for category in vim.fs.dir(plugin_root) do
    for name in vim.fs.dir(plugin_root .. category) do
        -- A spec is either a module or a directory with init.lua.
        local plugin = require("plugins." .. category .. "." .. name:gsub("%.lua$", ""))
        for _, entry in ipairs(type(plugin[1]) == "table" and plugin or { plugin }) do
            for _, key in ipairs(type(entry.keys) == "table" and entry.keys or {}) do
                local modes = type(key.mode) == "table" and key.mode or { key.mode or "n" }
                -- Filetype-local keys intentionally override globals.
                if not key.ft and vim.tbl_contains(modes, "n") then
                    local lhs = normalized(key[1])
                    assert(not owned[lhs], key[1] .. " (" .. name .. ") collides with: " .. tostring(owned[lhs]))
                    owned[lhs] = category .. "/" .. name
                end
            end
        end
    end
end
print "PASS: quit-only <leader>q, local Quarto preview, group-only Which-key, single HTTP mapping owner, no shadowed keys"
