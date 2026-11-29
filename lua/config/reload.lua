local M = {}

function M.reload()
    if require("config.runtime").setup(true) then
        vim.notify("Editor configuration reloaded. Restart Neovim to apply plugin changes.", vim.log.levels.INFO)
    end
end

return M
