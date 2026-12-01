local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local ui = require "config.ui"
local api = vim.api
local function apply(red, blue, green, surface)
    api.nvim_set_hl(0, "DiagnosticError", { fg = red })
    api.nvim_set_hl(0, "Function", { fg = blue })
    api.nvim_set_hl(0, "DiagnosticOk", { fg = green })
    api.nvim_set_hl(0, "NormalFloat", { bg = surface })
    api.nvim_exec_autocmds("ColorScheme", {})
end
require("config.highlight").setup()
require("features.oil.git").setup()
apply("#cc1122", "#2255aa", "#338844", "#eeeeee")
assert(ui.color "error" == "#cc1122")
assert(ui.color "accent" == "#2255aa")
assert(api.nvim_get_hl(0, { name = "OilGitAdded" }).fg == tonumber("338844", 16))
assert(ui.color "surface" == "#eeeeee")
apply("#ff3344", "#5599ff", "#66aa77", "#222222")
assert(ui.color "error" == "#ff3344")
assert(api.nvim_get_hl(0, { name = "OilGitAdded" }).fg == tonumber("66aa77", 16))
ui.border = "double"
assert(require("plugins.ui.which-key").opts.win.border == "double")
assert(require("plugins.navigation.oil")[1].opts.float.border == "double")
assert(require("plugins.lsp.lspconfig")[1].dependencies[1].dependencies[1].opts.ui.border == "double")
assert(ui.border_chars("FloatBorder")[1][1] == "╔")
local config = require "config.completion"()
assert(config.completion.menu.border[1][1] == "╔")
require("config.diagnostics").setup()
assert(vim.diagnostic.config().signs.text[vim.diagnostic.severity.ERROR] == ui.icons.signs.error)

-- Reload removes the old terminal-spacing and split-equalization hooks too.
local legacy_calls = 0
for _, name in ipairs({ "KittyConfig", "AutoResize" }) do
    api.nvim_create_autocmd("VimResized", {
        group = api.nvim_create_augroup(name, { clear = true }),
        callback = function()
            legacy_calls = legacy_calls + 1
        end,
    })
end
require("config.autocmds").setup()
vim.o.columns = 120
vim.cmd "vsplit"
api.nvim_win_set_width(0, 25)
local width = api.nvim_win_get_width(0)
api.nvim_exec_autocmds("VimResized", {})
assert(api.nvim_win_get_width(0) == width, "resizing must not equalize arranged splits")
assert(legacy_calls == 0, "reload must remove legacy layout/spacing hooks")
for _, name in ipairs({ "KittyConfig", "AutoResize" }) do
    assert(#api.nvim_get_autocmds({ group = name }) == 0)
end
print "PASS: semantic colors follow theme changes; shared borders, completion styling, and diagnostic icons"
