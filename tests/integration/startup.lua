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
vim.api.nvim_del_augroup_by_id(group)
print "PASS: real first-file startup, FilePost loading, native LSP overrides"
