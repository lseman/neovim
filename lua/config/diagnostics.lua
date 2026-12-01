local M = {}

function M.setup()
    local icons = require("config.ui").icons.signs
    -- Native diagnostics display virtual lines only for the current line.
    vim.diagnostic.config({
        virtual_text = false,
        virtual_lines = {
            current_line = true,
        },
        signs = {
            text = {
                [vim.diagnostic.severity.ERROR] = icons.error,
                [vim.diagnostic.severity.WARN] = icons.warn,
                [vim.diagnostic.severity.INFO] = icons.info,
                [vim.diagnostic.severity.HINT] = icons.hint,
            },
        },
        underline = {
            severity = {
                min = vim.diagnostic.severity.WARN,
            },
        },
        severity_sort = true,
    })
end

return M
