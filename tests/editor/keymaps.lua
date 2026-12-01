-- Run: nvim --headless -u NONE -i NONE -l tests/editor/keymaps.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.g.mapleader = " "
local builtin = {}
local modes = { "n", "x", "o", "i", "s", "t", "c" }
for _, mode in ipairs(modes) do
    builtin[mode] = {}
    for _, map in ipairs(vim.api.nvim_get_keymap(mode)) do
        builtin[mode][map.lhs] = map.desc or map.rhs or ""
    end
end
require("config.keymaps").setup()
require("config.commands").setup()
require("config.python").setup()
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
for _, mode in ipairs(modes) do
    owned[mode] = {}
    for _, map in ipairs(vim.api.nvim_get_keymap(mode)) do
        local desc = map.desc or map.rhs or ""
        -- Plugins may replace Neovim's defaults, but not the config's own.
        if builtin[mode][map.lhs] ~= desc then
            owned[mode][vim.keycode(map.lhs)] = desc
        end
    end
end
local plugin_root = root .. "/lua/plugins/"
for category in vim.fs.dir(plugin_root) do
    for name in vim.fs.dir(plugin_root .. category) do
        -- Each category contains specification files; helpers live outside plugins/.
        local plugin = require("plugins." .. category .. "." .. name:gsub("%.lua$", ""))
        for _, entry in ipairs(type(plugin[1]) == "table" and plugin or { plugin }) do
            for _, key in ipairs(type(entry.keys) == "table" and entry.keys or {}) do
                local key_modes = type(key.mode) == "table" and key.mode or { key.mode or "n" }
                if vim.tbl_contains(key_modes, "v") then
                    key_modes = vim.tbl_filter(function(mode)
                        return mode ~= "v"
                    end, key_modes)
                    vim.list_extend(key_modes, { "x", "s" })
                end
                -- Filetype-local keys intentionally override globals.
                for _, mode in ipairs(key_modes) do
                    if not key.ft then
                        local lhs = normalized(key[1])
                        assert(
                            not owned[mode][lhs],
                            key[1] .. " (" .. name .. ") collides with: " .. tostring(owned[mode][lhs])
                        )
                        owned[mode][lhs] = category .. "/" .. name
                    end
                end
            end
        end
    end
end
-- A group prefix must not also execute an action (for example Qa and Qal).
for mode, keys in pairs(owned) do
    for lhs in pairs(keys) do
        if vim.startswith(lhs, " ") then
            for other in pairs(keys) do
                assert(lhs == other or not vim.startswith(other, lhs), mode .. ": " .. lhs .. " delays " .. other)
            end
        end
    end
end
print "PASS: quit-only <leader>q, group-only Which-key, single HTTP mapping owner, no shadowed keys"

-- Buffer-local Gitsigns actions must not shadow global Harpoon shortcuts.
package.loaded.gitsigns = setmetatable({}, {
    __index = function()
        return function() end
    end,
})
require("plugins.git.gitsigns").opts.on_attach(0)
assert(vim.fn.maparg(" hd", "n", false, true).buffer ~= 1, "Git must not claim Harpoon remove")
assert(vim.fn.maparg(" ghd", "n", false, true).buffer == 1, "Git diff belongs under Git hunks")
for _, map in ipairs(vim.api.nvim_buf_get_keymap(0, "n")) do
    assert(not vim.startswith(map.lhs, " h"), "Git actions must leave the Harpoon group free")
    assert(not vim.startswith(map.lhs, " t"), "Git toggles must leave the tabs group free")
end
print "PASS: Git buffer mappings preserve Harpoon and tab groups"

-- Familiar editing keys are a compatibility contract, including their modes.
for _, binding in ipairs({
    { "x", "<C-c>", '"+y' },
    { "n", "<C-v>", '"+p' },
    { "n", "<C-S-v>", '"+P' },
    { "i", "<C-v>", "<C-R>+" },
    { "x", "<C-v>", '"_dP' },
    { "n", "<C-z>", "u" },
    { "n", "<C-S-z>", "<C-R>" },
    { "i", "<C-z>", "<C-O>u" },
    { "i", "<C-S-z>", "<C-O><C-R>" },
    { "x", "<Tab>", ">gv" },
    { "x", "<S-Tab>", "<gv" },
}) do
    assert(vim.fn.maparg(binding[2], binding[1]) == binding[3], "changed editing shortcut: " .. binding[2])
end
local saved
package.loaded["editor.sessions"] = {
    save = function(opts)
        saved = opts
    end,
}
vim.fn.maparg(" Ss", "n", false, true).callback()
assert(saved and saved.explicit, "session save shortcut must work when autosave is disabled")
print "PASS: editing shortcuts preserved, explicit session save, and no leader prefix delays"
