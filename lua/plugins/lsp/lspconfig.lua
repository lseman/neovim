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
                    { "mason-org/mason.nvim", opts = { ui = { border = require("config.ui").border } } },
                },
                opts = {
                    ensure_installed = { "basedpyright", "ruff", "lua_ls", "biome", "copilot" },
                    automatic_enable = false,
                },
            },
            "p00f/clangd_extensions.nvim",
        },

        config = function()
            local ok, blink = pcall(require, "blink.cmp")
            local capabilities = ok and blink.get_lsp_capabilities() or vim.lsp.protocol.make_client_capabilities()

            local ok_clangd, clangd_extensions = pcall(require, "clangd_extensions")
            if ok_clangd then
                clangd_extensions.setup({})
            end

            vim.lsp.config("*", { capabilities = capabilities, on_attach = require("editor.lsp").attach })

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
                    if
                        client
                        and not require("config.buffer").is_large(args.buf)
                        and client:supports_method "textDocument/inlineCompletion"
                    then
                        vim.lsp.inline_completion.enable(true, { bufnr = args.buf })
                    end
                end,
            })
        end,
    },
}
