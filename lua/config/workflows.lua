-- Compatibility for existing local configuration.
local M = {}
function M.setup()
    return require("config.python").setup()
end
return M
