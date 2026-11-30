vim.g.snacks_animate = false

return {
    "folke/snacks.nvim",
    lazy = false,
    priority = 1000,

    ---@type snacks.Config
    opts = {
        dashboard = require "features.dashboard",
        bigfile = {
            enabled = false, -- editor.buffer owns content-aware guards without replacing filetypes.
        },
        explorer = {
            enabled = true,
            replace_netrw = false,
            trash = true,
        },
        indent = {
            enabled = true,
        },
        image = {
            enabled = true,
            doc = {
                enabled = true,
                inline = true,
                float = true,
                max_width = 80,
                max_height = 40,
            },
            -- render-markdown.nvim (latex2text) handles $...$/$$...$$ instead;
            -- keeps plot/image display working while avoiding double-rendering.
            math = {
                enabled = false,
            },
            img_dirs = { "img", "images", "assets", "static", "public", "media", "attachments" },
            formats = {
                "png",
                "jpg",
                "jpeg",
                "gif",
                "bmp",
                "webp",
                "tiff",
                "heic",
                "avif",
                "mp4",
                "mov",
                "avi",
                "mkv",
                "webm",
                "pdf",
                "icns",
                "svg",
            },
        },
        input = {
            enabled = true,
        },
        lazygit = {
            enabled = true,
            win = {
                position = "bottom",
                height = 0,
            },
        },
        picker = require "plugins.ui.snacks.picker",
        quickfile = {
            enabled = true,
        },
        profiler = {
            enabled = false, -- rarely used, saves startup time
        },
        scratch = {
            enabled = true,
        },
        scope = {
            enabled = false, -- rarely used, saves startup time
        },
        statuscolumn = {
            enabled = true,
        },
        words = {
            enabled = true,
        },
        notifier = {
            enabled = true,
            timeout = 3000,
            style = "compact",
        },
        terminal = {
            win = {
                position = "bottom",
                height = 0.32,
            },
        },
        toggle = {
            enabled = true,
        },
        zen = {
            enabled = false,
        },
    },

    keys = require "plugins.ui.snacks.keys",
    init = function()
        require("features.explorer.drag").setup()
        require("features.explorer.sidebar").setup()
        require("features.startup").setup()
        vim.api.nvim_create_autocmd("User", {
            pattern = "VeryLazy",
            callback = function()
                Snacks.toggle
                    .option("spell", {
                        name = "Spelling",
                    })
                    :map "<leader>us"
                Snacks.toggle
                    .option("wrap", {
                        name = "Wrap",
                    })
                    :map "<leader>uw"
                Snacks.toggle
                    .option("relativenumber", {
                        name = "Relative Number",
                    })
                    :map "<leader>uL"
                Snacks.toggle.diagnostics():map "<leader>ud"
                Snacks.toggle.line_number():map "<leader>ul"
                Snacks.toggle
                    .option("conceallevel", {
                        off = 0,
                        on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2,
                        name = "Conceal",
                    })
                    :map "<leader>uc"
                Snacks.toggle.treesitter():map "<leader>uT"
                Snacks.toggle.inlay_hints():map "<leader>uh"
                Snacks.toggle.indent():map "<leader>ug"
                Snacks.toggle.words():map "<leader>uW"
                Snacks.toggle.profiler():map "<leader>uP"
            end,
        })
    end,
}
