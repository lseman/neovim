if vim.fn.has "nvim-0.12" == 0 then
    vim.api.nvim_echo({ { "This configuration requires Neovim 0.12 or newer", "ErrorMsg" } }, true, { err = true })
    return
end

require("config.compat").setup()

-- oil.nvim owns directory buffers: disable Neovim's directory plugin and netrw.
vim.g.loaded_nvim_dir_plugin = 1
vim.g.loaded_netrwPlugin = 1

if vim.loader then
    vim.loader.enable()
end

vim.g.mapleader = " "
vim.g.maplocalleader = ","

-- No remote plugins remain; ignore stale manifests from the former notebook stack.
vim.g.loaded_remote_plugins = 1
-- Nothing uses :python3; skip the host lookup in the Python ftplugin.
vim.g.loaded_python3_provider = 0
if not require("config.bootstrap").setup() then
    return
end

require("config.runtime").setup()
