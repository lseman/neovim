local M = {}

-- Native 0.12 diagnostics: virtual_lines.current_line provides IDE-like
-- inline diagnostic display on the current line, updating automatically
-- on CursorMoved. No custom timer or autocmd machinery needed.
vim.diagnostic.config({
    virtual_text = false,
    virtual_lines = {
        current_line = true,
    },
    signs = {
        text = {
            [vim.diagnostic.severity.ERROR] = "󰅚",
            [vim.diagnostic.severity.WARN] = "󰀪",
            [vim.diagnostic.severity.INFO] = "󰋽",
            [vim.diagnostic.severity.HINT] = "󰌶",
        },
    },
    underline = {
        severity = {
            min = vim.diagnostic.severity.WARN,
        },
    },
    severity_sort = true,
})

M.toggle = function()
    local enabled = vim.diagnostic.is_enabled({ bufnr = 0 })
    vim.diagnostic.enable(not enabled, { bufnr = 0 })
    vim.notify(enabled and "Diagnostics disabled" or "Diagnostics enabled", vim.log.levels.INFO)
end

M.status = function()
    return vim.diagnostic.is_enabled({ bufnr = 0 })
end

return M
