local M = {}

function M.setup()
    vim.api.nvim_create_user_command("ThemePaletteRefresh", function()
        require("theme_picker.palette").invalidate()
        local picker = require "theme_picker.picker"
        picker.close()
        picker.open()
    end, { desc = "Rebuild cached theme swatches in the background" })
    require("theme_picker.state").restore()
end

for _, method in ipairs({ "open", "close", "toggle" }) do
    M[method] = function(...)
        return require("theme_picker.picker")[method](...)
    end
end

return M
