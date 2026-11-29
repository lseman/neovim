-- Run with the full installed plugin set:
-- nvim --headless -u ./init.lua lua/features/python/environment.lua '+luafile tests/integration/startup.lua' +qa
local count = 0
local group = vim.api.nvim_create_augroup("StartupSmoke", { clear = true })
vim.api.nvim_create_autocmd("FileType", {
    group = group,
    callback = function()
        count = count + 1
    end,
})
vim.api.nvim_exec_autocmds("UIEnter", {})
vim.wait(100)
assert(count == 0, "FilePost must not replay FileType after the first file has loaded")
assert(vim.g.config_file_post and vim.bo.filetype == "lua")
assert(package.loaded.flash, "FilePost must load its plugins for the first file")
assert(vim.lsp.config.clangd.offset_encoding == "utf-16")
for _, server in ipairs({ "basedpyright", "ruff", "clangd", "lua_ls", "biome", "vhdl_ls", "copilot" }) do
    assert(
        type(vim.lsp.config[server].cmd) == "function",
        server .. " must resolve its executable per project at launch"
    )
end
local sessions, buffers = require "editor.sessions", require "editor.tab_buffers"
vim.o.number = false
vim.cmd.Reload()
assert(vim.o.number, "reload reapplies preferences")
assert(
    require "editor.sessions" == sessions and require "editor.tab_buffers" == buffers,
    "reload preserves live module state"
)
local after = #vim.api.nvim_get_autocmds({})
vim.cmd.Reload()
assert(#vim.api.nvim_get_autocmds({}) == after, "repeated reload does not duplicate callbacks")
for _, command in ipairs({ "SessionLoad", "SessionSave", "RootInfo", "FormatInfo", "KeymapsExport", "ConfigHealth" }) do
    assert(vim.fn.exists(":" .. command) == 2, "missing command: " .. command)
end
assert(not require("lazy.core.config").plugins.neotest)
assert(vim.fn.maparg(" tn", "n") == "<Cmd>tabnew<CR>")
vim.api.nvim_del_augroup_by_id(group)
print "PASS: real startup/reload, FilePost loading, native LSP overrides, commands, and preserved state"
