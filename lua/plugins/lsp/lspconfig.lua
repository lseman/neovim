local catalog = require("editor.tools.catalog").servers
local servers, ensured = {}, {}
for name, tool in pairs(catalog) do
    servers[#servers + 1] = name
    if tool.ensure then
        ensured[#ensured + 1] = name
    end
end
table.sort(servers)
table.sort(ensured)

return {
    {
        "neovim/nvim-lspconfig",
        event = { "BufReadPre", "BufNewFile" },
        -- Use the native Copilot config absent from the previously installed stable release.
        branch = "master",
        dependencies = {
            {
                "mason-org/mason-lspconfig.nvim",
                dependencies = {
                    { "mason-org/mason.nvim", opts = { ui = { border = require("config.ui").border } } },
                },
                opts = {
                    ensure_installed = ensured,
                    automatic_enable = false,
                },
            },
            "p00f/clangd_extensions.nvim",
        },

        config = function()
            local capabilities = require("editor.lsp.capabilities").capabilities()

            local ok_clangd, clangd_extensions = pcall(require, "clangd_extensions")
            if ok_clangd then
                clangd_extensions.setup({})
            end

            vim.lsp.config("*", { capabilities = capabilities })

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

            for _, server in ipairs(servers) do
                local command = vim.lsp.config[server].cmd
                -- Preserve explicit custom commands and function-based transports.
                if type(command) == "table" and command[1] == catalog[server].command then
                    vim.lsp.config(server, { cmd = require("editor.tools").lsp_command(server, command) })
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
                        and not require("editor.buffers").is_large(args.buf)
                        and client:supports_method "textDocument/inlineCompletion"
                    then
                        vim.lsp.inline_completion.enable(true, { bufnr = args.buf })
                    end
                end,
            })
        end,
    },
}
