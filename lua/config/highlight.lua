local highlight_styles = {
    Comment = {
        italic = true,
    },
    ["@comment"] = {
        italic = true,
    },
    ["@comment.documentation"] = {
        italic = true,
    },
    ["@string.documentation"] = {
        italic = true,
    },
    pythonDocString = {
        italic = true,
    },
    Function = {
        italic = false,
    },
    Type = {
        italic = false,
    },
    ["@keyword"] = {
        italic = false,
    },
    ["@variable"] = {
        bold = false,
    },
    ["@property"] = {
        italic = false,
    },
    ["@parameter"] = {
        italic = false,
    },
}

local function merge_style(group, style)
    local ok, current = pcall(vim.api.nvim_get_hl, 0, {
        name = group,
        link = false,
    })
    if not ok then
        current = {}
    end

    local merged = vim.tbl_extend("force", current or {}, style)
    vim.api.nvim_set_hl(0, group, merged)
end

local function apply_highlights()
    local ui = require "config.ui"
    local semantic = {
        MoltenOutputBorder = { fg = ui.color "accent", bold = false },
        MoltenOutputBorderSuccess = { fg = ui.color "success" },
        MoltenOutputBorderFail = { fg = ui.color "error" },
        MoltenOutputWin = { bg = "NONE" },
        MoltenOutputFooter = { fg = ui.color "muted", italic = true },
        MoltenCell = { bg = ui.color "surface" },
    }
    for group, style in pairs(semantic) do
        vim.api.nvim_set_hl(0, group, style)
    end
    for group, style in pairs(highlight_styles) do
        merge_style(group, style)
    end
end

local M = {}

function M.setup()
    apply_highlights()

    vim.api.nvim_create_autocmd("ColorScheme", {
        group = vim.api.nvim_create_augroup("ConfigHighlights", {
            clear = true,
        }),
        callback = apply_highlights,
        desc = "Re-apply custom highlight overrides on colorscheme changes",
    })
end

return M
