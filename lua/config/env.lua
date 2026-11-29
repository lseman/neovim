local M = {}

function M.status(buf)
    return require("editor.statusline").environment(buf)
end

return M
