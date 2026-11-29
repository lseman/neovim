local servers = { "basedpyright", "ruff", "clangd", "lua_ls", "biome", "vhdl_ls", "copilot" }

return {
    {
        "neovim/nvim-lspconfig",
        event = { "BufReadPre", "BufNewFile" },
        version = "*", -- pinned by :Lazy update
        dependencies = {
            {
                "mason-org/mason-lspconfig.nvim",
                dependencies = {
                    { "mason-org/mason.nvim", opts = { ui = { border = "rounded" } } },
                },
                opts = {
                    ensure_installed = { "basedpyright", "ruff", "lua_ls", "biome", "copilot" },
                    automatic_enable = false,
                },
            },
            "p00f/clangd_extensions.nvim",
            "Civitasv/cmake-tools.nvim",
        },

        config = function()
            local interactive_rename = require "plugins.lsp.interactive-rename"
            local signature = require "plugins.lsp.signature"
            -- Advertise completion support before servers initialize without
            -- loading blink ahead of its InsertEnter/CmdlineEnter triggers.
            -- Neovim 0.12 supplies the base; these fields match blink v2.
            local capabilities = vim.lsp.protocol.make_client_capabilities()
            local completion = capabilities.textDocument.completion
            completion.completionItem.resolveSupport.properties = {
                "documentation", "detail", "additionalTextEdits", "command", "data",
            }
            completion.completionItem.insertTextModeSupport = { valueSet = { 1 } }
            completion.completionList.itemDefaults = {
                "commitCharacters", "editRange", "insertTextFormat", "insertTextMode", "data",
            }
            completion.contextSupport = true
            completion.insertTextMode = 1

            local function diagnostic_jump(count)
                return function()
                    vim.diagnostic.jump({ count = count })
                end
            end

            local function lsp_picker(snacks_name, opts)
                return function()
                    Snacks.picker[snacks_name](opts or {})
                end
            end

            local on_attach = function(client, bufnr)
                if require("config.buffer").is_large(bufnr) then
                    vim.schedule(function()
                        if vim.api.nvim_buf_is_valid(bufnr) then vim.lsp.buf_detach_client(bufnr, client.id) end
                    end)
                    return
                end
                signature.setup(client, bufnr)
                local map = function(mode, lhs, rhs, desc)
                    vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc, silent = true })
                end

                map("n", "gd", lsp_picker "lsp_definitions", "Definition")
                map("n", "gD", lsp_picker "lsp_declarations", "Declaration")
                map("n", "<leader>D", lsp_picker "lsp_type_definitions", "Type definition")
                map("n", "gr", lsp_picker "lsp_references", "References")
                map("n", "gI", lsp_picker "lsp_implementations", "Implementation")
                map("n", "K", vim.lsp.buf.hover, "Hover")
                map("n", "<leader>rn", interactive_rename, "Interactive Rename")
                map({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, "Code Action")
                map("n", "<leader>sh", vim.lsp.buf.signature_help, "Signature Help")
                map("n", "<leader>ds", lsp_picker "lsp_symbols", "Doc Symbols")
                map("n", "<leader>ws", lsp_picker "lsp_workspace_symbols", "WS Symbols")
                map("n", "<leader>dl", vim.diagnostic.open_float, "Line diag")
                map("n", "]d", diagnostic_jump(1), "Next diagnostic")
                map("n", "[d", diagnostic_jump(-1), "Prev diagnostic")
            end

            local ok_clangd, clangd_extensions = pcall(require, "clangd_extensions")
            if ok_clangd then
                clangd_extensions.setup({})
            end

            vim.lsp.config("*", { capabilities = capabilities, on_attach = on_attach })

            vim.lsp.config("basedpyright", {
                settings = {
                    basedpyright = {
                        analysis = {
                            typeCheckingMode = "standard",
                            diagnosticSeverityOverrides = {
                                reportUnusedImport = "none",
                                reportUnusedVariable = "none",
                                reportUnusedExpression = "none",
                                reportDuplicateImport = "none",
                                reportMissingImports = "warning",
                            },
                            autoImportCompletions = true,
                            useLibraryCodeForTypes = true,
                        },
                    },
                },
            })

            vim.lsp.config("clangd", {
                -- 0.12 reads top-level offset_encoding; capabilities.offsetEncoding is ignored
                offset_encoding = "utf-16",
                cmd = {
                    "clangd",
                    "--background-index",
                    "--header-insertion=iwyu",
                    "--function-arg-placeholders",
                    "--fallback-style=llvm",
                    "--all-scopes-completion",
                    "--completion-style=detailed",
                },
            })

            vim.lsp.config("lua_ls", {
                settings = {
                    Lua = {
                        workspace = {
                            checkThirdParty = false,
                        },
                        completion = {
                            callSnippet = "Replace",
                        },
                    },
                },
            })

            vim.lsp.config("vhdl_ls", {
                root_markers = { { "vhdl_ls.toml", "Makefile", "src", "rtl", "lib" }, ".git" },
            })

            -- Attach Copilot only where real code LSP servers attach: its value is
            -- inline completion, so prose buffers gain nothing from the server.
            do
                local code_fts = {}
                for _, server in ipairs(servers) do
                    if server ~= "copilot" then
                        for _, ft in ipairs(vim.lsp.config[server].filetypes or {}) do
                            code_fts[ft] = true
                        end
                    end
                end
                if next(code_fts) then
                    vim.lsp.config("copilot", { filetypes = vim.tbl_keys(code_fts) })
                end
            end

            vim.lsp.enable(servers)

            -- Native LSP inline completion (0.12): copilot-language-server (via
            -- nvim-lspconfig's bundled `lsp/copilot.lua`) speaks
            -- textDocument/inlineCompletion, so no ghost-text plugin is needed.
            vim.api.nvim_create_autocmd("LspAttach", {
                group = vim.api.nvim_create_augroup("ConfigInlineCompletion", { clear = true }),
                callback = function(args)
                    local client = vim.lsp.get_client_by_id(args.data.client_id)
                    if client and not require("config.buffer").is_large(args.buf)
                        and client:supports_method "textDocument/inlineCompletion" then
                        vim.lsp.inline_completion.enable(true, { bufnr = args.buf })
                    end
                end,
            })

            require("cmake-tools").setup({
                cmake_build_directory = "build",
                cmake_generate_options = { "-DCMAKE_EXPORT_COMPILE_COMMANDS=1" },
            })
        end,
    },
}
