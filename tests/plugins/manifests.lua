-- Run: nvim --headless -u NONE -i NONE -l tests/plugins/manifests.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local lazy_path = vim.fn.stdpath "data" .. "/lazy/lazy.nvim"
assert(vim.fn.isdirectory(lazy_path) == 1, "Install lazy.nvim before running this test")
vim.opt.rtp:prepend(lazy_path)
local config = require "lazy.core.config"
config.options = vim.deepcopy(config.defaults)
local specs
-- Capture the real config's setup options, then pass its entire spec tree to
-- Lazy's real parser. No downloads, plugin initialization, or lockfile writes.
package.loaded.lazy = {
    setup = function(opts)
        specs = opts.spec
    end,
}
dofile(root .. "/lua/config/lazy.lua")
local spec = require("lazy.core.plugin").Spec.new(specs, { pkg = false })
local errors = {}
for _, notification in ipairs(spec.notifs) do
    if notification.level >= vim.log.levels.ERROR then
        table.insert(errors, notification.msg)
    end
end
assert(#errors == 0, table.concat(errors, "\n"))
for _, name in ipairs({
    "nvim-lspconfig",
    "nvim-treesitter",
    "flash.nvim",
    "snacks.nvim",
    "oil.nvim",
    "gitsigns.nvim",
    "notebook.nvim",
}) do
    assert(spec.plugins[name], name .. " was not imported from its category directory")
end
-- Every plugin directory must be imported, and no spec may sit outside one.
local imported = {}
for _, entry in ipairs(specs) do
    imported[entry.import] = true
end
for name, kind in vim.fs.dir(root .. "/lua/plugins") do
    assert(kind == "directory", name .. " belongs in a category directory under lua/plugins")
    assert(imported["plugins." .. name], "config.lazy does not import plugins." .. name)
    for file, entry_kind in vim.fs.dir(root .. "/lua/plugins/" .. name) do
        assert(
            entry_kind == "file" and file:match "%.lua$",
            "plugins/" .. name .. "/" .. file .. ": keep categories flat and place helpers under config/ or features/"
        )
    end
end
for _, name in ipairs({ "neotest", "neotest-python", "nvim-nio" }) do
    assert(not spec.plugins[name], name .. " must not be registered")
end
assert(not spec.plugins["claudecode.nvim"], "Claude Code must not be registered")
for _, name in ipairs({ "molten-nvim", "quarto-nvim", "otter.nvim", "jupytext.nvim", "vim-snippets" }) do
    assert(not spec.plugins[name], name .. " was replaced or removed and must not be registered")
end
assert(vim.tbl_contains(spec.plugins["nvim-treesitter"].opts.ensure_installed, "rust"))
assert(spec.plugins["theme-picker"] and vim.fn.isdirectory(spec.plugins["theme-picker"].dir) == 1)
assert(spec.plugins["theme-picker"].priority > spec.plugins["snacks.nvim"].priority)
assert(spec.plugins["snacks.nvim"].lazy == false, "Snacks must register first-buffer hooks at startup")
assert(not spec.plugins["luvit-meta"], "LuaLS supplies the luv addon")
print "PASS: complete Lazy spec tree parses; every plugin directory is imported"
