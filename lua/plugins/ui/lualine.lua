return {
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    init = function()
        vim.o.showtabline = 2 -- Reserve the row before restoring split sizes.
    end,
    dependencies = { "nvim-tree/nvim-web-devicons" },

    config = function()
        -- Format file size nicely
        local function format_filesize(size_str)
            local size = tonumber(size_str)
            if not size or size <= 0 then
                return ""
            end
            if size < 1024 then
                return string.format("%d B", size)
            elseif size < 1024 * 1024 then
                return string.format("%.1f KB", size / 1024)
            else
                return string.format("%.2f MB", size / (1024 * 1024))
            end
        end

        -- LSP diagnostic icons
        local ui = require "config.ui"
        local diagnostic_symbols = ui.icons.diagnostics

        local status = require "editor.statusline"
        status.setup()

        require("lualine").setup({
            options = {
                icons_enabled = true,
                theme = "auto",
                component_separators = {
                    left = "",
                    right = "",
                },
                section_separators = {
                    left = "",
                    right = "",
                },
                disabled_filetypes = {
                    statusline = { "snacks_picker_list" },
                    winbar = {},
                },
                always_divide_middle = true,
                globalstatus = true,
                refresh = {
                    statusline = 1000,
                    tabline = 1000,
                    winbar = 1000,
                },
            },

            sections = {
                lualine_a = { "mode" },
                lualine_b = {
                    "branch",
                    "diff",
                    {
                        "diagnostics",
                        sources = { "nvim_diagnostic" },
                        symbols = diagnostic_symbols,
                        colored = true,
                        update_in_insert = false,
                    },
                },
                lualine_c = {
                    {
                        "filename",
                        path = 1,
                        symbols = {
                            modified = "●",
                            readonly = "",
                            unnamed = "[No Name]",
                        },
                    },
                },
                lualine_x = {
                    {
                        function()
                            return status.environment()
                        end,
                        color = function()
                            return { fg = ui.color "success", gui = "bold" }
                        end,
                    },
                    {
                        function()
                            return status.kernel()
                        end,
                        color = function()
                            return { fg = ui.color "warning", gui = "bold" }
                        end,
                    },
                    {
                        function()
                            return status.task()
                        end,
                        color = function()
                            return { fg = ui.color "warning" }
                        end,
                    },
                    "encoding",
                    "fileformat",
                    "filetype",
                    {
                        "filesize",
                        fmt = format_filesize,
                    },
                },
                lualine_y = { "progress", "location" },
                lualine_z = { {
                    "datetime",
                    style = "%H:%M",
                } },
            },

            inactive_sections = {
                lualine_a = {},
                lualine_b = {},
                lualine_c = {
                    {
                        "filename",
                        path = 1,
                    },
                    {
                        function()
                            return status.environment()
                        end,
                        icon = "",
                        color = function()
                            return { fg = ui.color "success", gui = "bold" }
                        end,
                    },
                },
                lualine_x = { "location" },
                lualine_y = {},
                lualine_z = {},
            },

            tabline = {
                lualine_a = { { require "editor.buffers.tabline" } },
                lualine_z = { "tabs" },
            },

            extensions = { "quickfix" },
        })
    end,
}
