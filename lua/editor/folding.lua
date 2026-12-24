local M = {}

local function update_folds(bufnr)
    if not vim.api.nvim_buf_is_loaded(bufnr) or vim.bo[bufnr].buftype ~= "" then
        return
    end
    if vim.b[bufnr].notebook_section_folds then
        return
    end
    local policy = require("editor.buffers").inspect(bufnr)
    if policy.restricted then
        return
    end
    local has_lsp = #vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/foldingRange" }) > 0
    for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
        vim.wo[win].foldexpr = has_lsp and "v:lua.vim.lsp.foldexpr()"
            or policy.treesitter and "v:lua.vim.treesitter.foldexpr()"
            or "0"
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
    vim.api.nvim_create_autocmd("User", {
        group = "ConfigFolding",
        pattern = "BufferPolicyChanged",
        callback = function(args)
            update_folds(args.data.buf)
        end,
    })
    local seen = {}
    for _, win in ipairs(vim.api.nvim_list_wins()) do
        local buf = vim.api.nvim_win_get_buf(win)
        if not seen[buf] then
            seen[buf] = true
            update_folds(buf)
        end
    end
end

return M
