local function python_formatter_command(_, ctx)
    return require("features.python.context").resolve(ctx.filename, "ruff").executable
end

local function python_formatter_env(_, ctx)
    return require("features.python.context").resolve(ctx.filename).env
end

return {
    "stevearc/conform.nvim",
    event = { "BufWritePre" },
    cmd = { "ConformInfo" },

    keys = {
        {
            "<leader>fm",
            function()
                require("conform").format({
                    async = true,
                    lsp_format = "fallback",
                    timeout_ms = 2500,
                })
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
        -- Format on save (main logic here)
        format_on_save = function(bufnr)
            -- Respect global/buffer toggle
            if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat or vim.b[bufnr].large_file then
                return
            end

            local ft = vim.bo[bufnr].filetype

            -- Skip very large files, vendor dirs, etc.
            local fname = vim.api.nvim_buf_get_name(bufnr)
            if
                fname:match "/node_modules/"
                or fname:match "/%.git/"
                or fname:match "/%.venv/"
                or fname:match "/site%-packages/"
                or vim.api.nvim_buf_line_count(bufnr) > 20000
                or require("config.buffer").is_large(bufnr)
            then
                return
            end

            -- Filetypes to never autoformat
            local no_auto = {
                sql = true,
                terraform = true,
            }
            if no_auto[ft] then
                return
            end

            -- Python: synchronous + no LSP fallback (ruff handles everything)
            if ft == "python" then
                return {
                    timeout_ms = 1500,
                    lsp_format = "never",
                    async = false,
                }
            end

            -- Most other filetypes: fast + LSP fallback ok
            return {
                timeout_ms = 800,
                lsp_format = "fallback",
                async = false,
            }
        end,

        -- Default fallback behavior
        default_format_opts = {
            lsp_format = "fallback",
        },

        -- Which formatters per filetype (order = execution order)
        formatters_by_ft = {
            lua = { "stylua" },

            -- Python: fix imports first → then format
            python = { "ruff_fix", "ruff_format" },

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

        -- Optional: visual mode range formatting
        vim.api.nvim_create_user_command("FormatRange", function(args)
            local last_line = vim.api.nvim_buf_get_lines(0, args.line2 - 1, args.line2, false)[1] or ""
            require("conform").format({
                async = true,
                lsp_format = "fallback",
                range = {
                    start = { args.line1, 0 },
                    ["end"] = { args.line2, #last_line },
                },
            })
        end, {
            range = true,
            desc = "Format selected range",
        })
    end,
}
