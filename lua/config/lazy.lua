-- lazy.nvim imports every module in these directories as a plugin spec.
-- Keep helper modules elsewhere.
local specs = {}
for _, category in ipairs({ "ui", "editor", "navigation", "lsp", "git", "notebooks" }) do
    specs[#specs + 1] = { import = "plugins." .. category }
end

require("lazy").setup({
    spec = specs,
    defaults = {
        lazy = true,
        version = false,
    },
    install = {
        missing = true,
        colorscheme = { "ayu", "habamax" },
    },
    ui = {
        border = require("config.ui").border,
    },
    checker = {
        enabled = false, -- Check for updates on demand with :Lazy check.
    },
    rocks = {
        enabled = false, -- No plugin here needs luarocks.
    },
    change_detection = {
        enabled = true,
        notify = false,
    },
    performance = {
        rtp = {
            disabled_plugins = { "gzip", "tarPlugin", "tohtml", "tutor", "zipPlugin" },
        },
    },
})
