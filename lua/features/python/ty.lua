local M = {}

function M.settings(source)
    local context = require("features.python.context").resolve(source)
    return {
        diagnosticMode = "openFilesOnly",
        configuration = { environment = { python = context.executable } },
    }
end

return M
