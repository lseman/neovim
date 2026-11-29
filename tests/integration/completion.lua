-- Run with the full installed plugin set and a real file:
-- nvim --headless -u ./init.lua lua/features/python/environment.lua '+luafile tests/integration/completion.lua' +qa
assert(
    not package.loaded["blink.cmp"] and not package.loaded.luasnip,
    "opening a file must not load completion or snippets"
)
vim.api.nvim_exec_autocmds("UIEnter", {})
vim.wait(50)
assert(not package.loaded["blink.cmp"] and not package.loaded.luasnip, "FilePost must keep completion lazy")
local event = vim.env.COMPLETION_EVENT or "InsertEnter"
if event == "CmdlineEnter" then
    vim.api.nvim_feedkeys(vim.keycode ":<Esc>", "xt", false)
else
    vim.api.nvim_feedkeys(vim.keycode "i<Esc>", "xt", false)
end
assert(package.loaded["blink.cmp"] and package.loaded.luasnip, "first completion trigger loads Blink and snippets")
assert(#vim.api.nvim_get_autocmds({ group = "LuaSnipCleanup" }) == 1, "snippet cleanup is configured on first use")
assert(require("blink.cmp.config").snippets.preset == "luasnip")
assert(
    vim.deep_equal(vim.lsp.config["*"].capabilities, require("editor.lsp.capabilities").capabilities()),
    "Blink startup preserves capabilities already advertised to LSP servers"
)
print("PASS: real lazy completion and snippets initialize on " .. event)
