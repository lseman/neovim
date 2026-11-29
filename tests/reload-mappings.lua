local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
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
local output = vim.fn.tempname()
vim.keymap.set("n", "<leader>|", "<Nop>", { desc = "Pipe | and newline\ntext" })
local lines = require("editor.keymap_export").write(output)
local text = table.concat(lines, "\n")
assert(text:find("Pipe \\| and newline text", 1, true) and text:find("&#124;", 1, true))
vim.fn.delete(output)
print "PASS: stale mapping removal, user replacements, deleted buffers, real reload, live Markdown export"
