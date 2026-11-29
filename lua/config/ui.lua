-- Shared visual preferences. Colors are resolved from the active colorscheme.
local existing = ...
local source = debug.getinfo(1, "S").source:sub(2)
local M = type(existing) == "table" and existing or {}
local preferences = {
    border = "rounded",
    spacing = { popup = { 1, 2 }, oil = 2, cheatsheet = 4 },
    icons = {
        diagnostics = { error = " ", warn = " ", info = " ", hint = " " },
        signs = { error = "󰅚", warn = "󰀪", info = "󰋽", hint = "󰌶" },
    },
}
for key, value in pairs(preferences) do
    M[key] = value
end

M.borders = {
    rounded = { "╭", "─", "╮", "│", "╯", "─", "╰", "│" },
    single = { "┌", "─", "┐", "│", "┘", "─", "└", "│" },
    double = { "╔", "═", "╗", "║", "╝", "═", "╚", "║" },
    solid = { " ", " ", " ", " ", " ", " ", " ", " " },
    none = { "", "", "", "", "", "", "", "" },
}

function M.border_chars(highlight, style)
    local chars = vim.deepcopy(M.borders[style or M.border] or M.borders.rounded)
    if highlight then
        return vim.tbl_map(function(char)
            return { char, highlight }
        end, chars)
    end
    return chars
end

local fallbacks = {
    dark = {
        bg = "#1e1e2e",
        fg = "#cdd6f4",
        surface = "#313244",
        muted = "#7f849c",
        red = "#f38ba8",
        orange = "#fab387",
        yellow = "#f9e2af",
        green = "#a6e3a1",
        cyan = "#94e2d5",
        blue = "#89b4fa",
        purple = "#cba6f7",
    },
    light = {
        bg = "#eff1f5",
        fg = "#4c4f69",
        surface = "#e6e9ef",
        muted = "#6c6f85",
        red = "#d20f39",
        orange = "#fe640b",
        yellow = "#df8e1d",
        green = "#40a02b",
        cyan = "#179299",
        blue = "#1e66f5",
        purple = "#8839ef",
    },
}

local groups = {
    bg = { "bg", "Normal", "NormalNC", "EndOfBuffer" },
    fg = { "fg", "Normal", "Statement" },
    surface = { "bg", "NormalFloat", "CursorLine" },
    muted = { "fg", "Comment", "NonText" },
    red = { "fg", "DiagnosticError", "ErrorMsg", "Identifier" },
    orange = { "fg", "DiagnosticWarn", "WarningMsg", "Number" },
    yellow = { "fg", "DiagnosticWarn", "Number", "Function" },
    green = { "fg", "DiagnosticOk", "String" },
    cyan = { "fg", "DiagnosticInfo", "Special", "Label" },
    blue = { "fg", "Function", "Constant", "Statement" },
    purple = { "fg", "Type", "StorageClass", "Structure" },
}
local roles = { accent = "blue", success = "green", warning = "yellow", error = "red", info = "cyan" }

function M.color(role)
    role = roles[role] or role
    local source = assert(groups[role], "Unknown UI color: " .. role)
    for i = 2, #source do
        local hl = vim.api.nvim_get_hl(0, { name = source[i], link = false, create = false })
        local value = hl[source[1]]
        if value then
            return string.format("#%06x", value)
        end
    end
    return fallbacks[vim.o.background][role]
end

function M.palette()
    local palette = {}
    for role in pairs(groups) do
        palette[role] = M.color(role)
    end
    return palette
end

function M.reload()
    -- Preserve the module table held by plugin callbacks while refreshing data
    -- and color functions from disk. Requiring the module remains side-effect free.
    local chunk, err = loadfile(source)
    assert(chunk, err)
    chunk(M)
end

return M
