local M = {}

local function update_folds(bufnr)
    if not vim.api.nvim_buf_is_valid(bufnr) or require("config.buffer").is_large(bufnr) then
        return
    end
    local has_lsp = #vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/foldingRange" }) > 0
    for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
        vim.wo[win].foldexpr = has_lsp and "v:lua.vim.lsp.foldexpr()" or "v:lua.vim.treesitter.foldexpr()"
        vim.wo[win].foldtext = has_lsp and "v:lua.vim.lsp.foldtext()" or "foldtext()"
    end
end

function M.setup()
    vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach", "BufWinEnter" }, {
        group = vim.api.nvim_create_augroup("ConfigFolding", { clear = true }),
        callback = function(args)
            -- LspDetach fires before the client has been removed from the buffer.
            vim.schedule(function()
                update_folds(args.buf)
            end)
        end,
        desc = "Select native LSP or Tree-sitter folds for each buffer window",
    })
end

return M
