local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.g.mapleader = " "
local mappings = require "editor.mappings"
local map = mappings.reset "test"
map({ "n", "v" }, "<leader>zz", "<Nop>", { desc = "Obsolete mapping" })
map("n", "<leader>zx", "<Nop>", { desc = "Replace me" })
vim.keymap.set("n", "<leader>zx", "gg", { desc = "User replacement" })
mappings.reset "test"
assert(vim.fn.maparg(" zz", "n") == "" and vim.fn.maparg(" zz", "x") == "" and vim.fn.maparg(" zz", "s") == "")
assert(vim.fn.maparg(" zx", "n") == "gg", "reload preserves mappings replaced by another owner")
local shadow = mappings.reset "shadow"
shadow("n", "<leader>zy", "<Nop>", { desc = "Global shortcut" })
vim.keymap.set("n", "<leader>zy", "gg", { buffer = true })
mappings.reset "shadow"
assert(vim.fn.maparg(" zy", "n") == "gg", "local override survives global cleanup")
vim.keymap.del("n", "<leader>zy", { buffer = true })
assert(vim.fn.maparg(" zy", "n", false, true).lhs == nil, "shadowed global binding was removed")
local buffer = vim.api.nvim_create_buf(true, false)
map = mappings.reset "buffer"
map("n", "<leader>zz", "<Nop>", { buffer = buffer, desc = "Temporary" })
vim.api.nvim_buf_delete(buffer, { force = true })
mappings.reset "buffer"

require("config.keymaps").setup()
map = mappings.reset "config.keymaps"
map("n", "<leader>obsolete", "<Nop>", { desc = "Removed from source" })
require("config.reload").reload()
assert(vim.fn.maparg(" obsolete", "n") == "", "real reload removes stale owned bindings")
assert(vim.fn.maparg(" qq", "n") ~= "", "reload reinstalls current mappings")
local ui = require "config.ui"
ui.border = "double"
vim.o.number = false
vim.cmd.Reload()
assert(
    vim.o.number and require "config.ui" == ui and ui.border == "rounded",
    "Reload refreshes preferences without invalidating callback references"
)
vim.o.number = false
vim.api.nvim_feedkeys(vim.keycode ":reload<CR>", "xt", false)
assert(vim.o.number, "typed lowercase :reload expands to Reload")
vim.o.number = false
vim.api.nvim_feedkeys(vim.keycode ':echo "reload"<CR>', "xt", false)
assert(not vim.o.number, "reload inside a command argument stays literal")
vim.cmd.Rconf()
assert(vim.o.number, "legacy Rconf alias remains available")
local output = vim.fn.tempname()
vim.keymap.set("n", "<leader>|", "<Nop>", { desc = "Pipe | and newline\ntext" })
local lines = require("editor.keymap_export").write(output)
local text = table.concat(lines, "\n")
assert(text:find("Pipe \\| and newline text", 1, true) and text:find("&#124;", 1, true))
vim.fn.delete(output)
print "PASS: stale mapping removal, user replacements, deleted buffers, real reload, live Markdown export"
