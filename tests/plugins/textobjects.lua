-- Run: nvim --headless -u NONE -i NONE -l tests/plugins/textobjects.lua
-- Uses the C parser bundled with Neovim.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/nvim-treesitter-textobjects")
vim.g.mapleader = " "
for _, dependency in ipairs(require("plugins.editor.treesitter").dependencies) do
    if dependency[1] == "nvim-treesitter/nvim-treesitter-textobjects" then
        dependency.config()
    end
end
local api = vim.api
api.nvim_buf_set_lines(0, 0, -1, false, {
    "int one(int a, int b) {",
    "  return a;",
    "}",
    "int two(void) {",
    "  return one(1, 2);",
    "}",
    "int three(void) {",
    "  return 3;",
    "}",
    "int four(void) { return 4; }",
    "int five(void) { return 5; }",
    "int six(void) { return 6; }",
})
vim.bo.filetype = "c"
vim.treesitter.get_parser(0, "c"):parse()
local function keys(input)
    api.nvim_feedkeys(vim.keycode(input), "xt", false)
end
local function at(line, message)
    assert(api.nvim_win_get_cursor(0)[1] == line, message .. ": " .. vim.inspect(api.nvim_win_get_cursor(0)))
end
keys "gg]f"
at(4, "next function")
keys "gg2]f"
at(7, "counted next function")
keys "gg3]f"
at(10, "larger count")
keys "2[f"
at(4, "previous function")
keys "]F"
at(6, "function end")
api.nvim_win_set_cursor(0, { 1, 8 })
keys " c>"
assert(api.nvim_get_current_line() == "int one(int b, int a) {", api.nvim_get_current_line())
keys " c<"
assert(api.nvim_get_current_line() == "int one(int a, int b) {", api.nvim_get_current_line())
api.nvim_win_set_cursor(0, { 1, 8 })
keys "daa"
assert(api.nvim_get_current_line():match "^int one%(%s*int b%) {$", api.nvim_get_current_line())
-- Filetypes without a parser must not raise errors.
vim.cmd.enew()
vim.bo.filetype = "text"
vim.v.errmsg = ""
for _, input in ipairs({ "]f", "[F", " c>", "daa" }) do
    keys(input)
end
assert(vim.v.errmsg == "", vim.v.errmsg)
print "PASS: function motions, argument text objects, and argument swaps"
