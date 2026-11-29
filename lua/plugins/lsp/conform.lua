local function python_formatter_command(_, ctx)
    return require("features.python.context").resolve(ctx.filename, "ruff").executable
end

local function python_formatter_env(_, ctx)
    return require("features.python.context").resolve(ctx.filename).env
end

return {
    "stevearc/conform.nvim",
    event = { "BufWritePre" },
    cmd = { "ConformInfo", "Format", "FormatRange", "FormatInfo" },

    keys = {
        {
            "<leader>fm",
            function()
                require("editor.format").format()
            end,
            desc = "Format buffer (Conform)",
        },
    },

    init = function()
        -- Global toggle for format-on-save
        if vim.g.disable_autoformat == nil then
            vim.g.disable_autoformat = false
        end

        vim.api.nvim_create_user_command("FormatDisable", function(args)
            if args.bang then
                vim.b.disable_autoformat = true
                vim.notify("Format-on-save disabled (buffer-local)", vim.log.levels.INFO)
            else
                vim.g.disable_autoformat = true
                vim.notify("Format-on-save disabled (global)", vim.log.levels.INFO)
            end
        end, {
            desc = "Disable autoformat-on-save",
            bang = true,
        })

        vim.api.nvim_create_user_command("FormatEnable", function(args)
            if args.bang then
                vim.b.disable_autoformat = false
            else
                vim.g.disable_autoformat = false
            end
            vim.notify(
                "Format-on-save enabled (" .. (args.bang and "buffer-local" or "global") .. ")",
                vim.log.levels.INFO
            )
        end, {
            desc = "Enable autoformat-on-save",
            bang = true,
        })
    end,

    opts = {
        format_on_save = function(bufnr)
            return require("editor.format").on_save(bufnr)
        end,

        -- Default fallback behavior
        default_format_opts = {
            lsp_format = "fallback",
        },

        -- Which formatters per filetype (order = execution order)
        formatters_by_ft = {
            lua = { "stylua" },

            -- Python: fix imports first → then format
            python = { "ruff_fix", "ruff_format", lsp_format = "never" },

            -- Web stack: prefer biome when config exists, then prettier*
            javascript = { "biome", "prettierd", "prettier", stop_after_first = true },
            typescript = { "biome", "prettierd", "prettier", stop_after_first = true },
            javascriptreact = { "biome", "prettierd", "prettier", stop_after_first = true },
            typescriptreact = { "biome", "prettierd", "prettier", stop_after_first = true },
            json = { "biome", "prettierd", "prettier", stop_after_first = true },
            jsonc = { "biome", "prettierd", "prettier", stop_after_first = true },

            yaml = { "prettierd", "prettier", stop_after_first = true },
            html = { "prettierd", "prettier", stop_after_first = true },
            css = { "prettierd", "prettier", stop_after_first = true },
            scss = { "prettierd", "prettier", stop_after_first = true },
            markdown = { "prettierd", "prettier", stop_after_first = true },

            cpp = { "clang-format" },
            c = { "clang-format" },
            java = { "google-java-format" },
            cmake = { "cmake-format" },

            go = { "goimports", "gofmt" },
        },

        -- Formatter customizations
        formatters = {
            ruff_fix = {
                command = python_formatter_command,
                env = python_formatter_env,
                prepend_args = {}, -- only organize imports
            },

            ruff_format = {
                command = python_formatter_command,
                env = python_formatter_env,
                -- inherits Black defaults; respects pyproject.toml
            },

            biome = {
                condition = function(_, ctx)
                    return vim.fs.find({ "biome.json", "biome.jsonc" }, {
                        upward = true,
                        path = vim.fs.dirname(ctx.filename),
                    })[1] ~= nil
                end,
            },

            -- Use Conform's built-in executable discovery, including node_modules/.bin.

            ["cmake-format"] = {
                prepend_args = {},
            },

            ["google-java-format"] = {
                -- no special args needed
            },

            goimports = {},
            gofmt = {},
        },

        -- Logging & error feedback
        notify_on_error = true,
        log_level = vim.log.levels.WARN,
    },

    config = function(_, opts)
        require("conform").setup(opts)

        require("editor.format").setup()
    end,
}
