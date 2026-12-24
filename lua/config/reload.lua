local M = {}

function M.reload()
    -- The dispatcher contains configuration only; its order can be edited too.
    package.loaded["config.reload"] = nil
    package.loaded["config.runtime"] = nil
    if require("config.runtime").setup(true) then
        vim.notify("Editor configuration reloaded. Restart Neovim to apply plugin changes.", vim.log.levels.INFO)
    end
end

return M
