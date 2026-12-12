-- Neovim 0.12 remains supported while plugins migrate to the 0.13 API names.
local M = {}
local uri_names = {
    from_buf = "uri_from_bufnr",
    from_fname = "uri_from_fname",
    to_buf = "uri_to_bufnr",
    to_fname = "uri_to_fname",
    encode = "uri_encode",
    decode = "uri_decode",
}

M.uri = {}
for name, legacy in pairs(uri_names) do
    M.uri[name] = vim.uri and vim.uri[name] or vim[legacy]
end

function M.setup()
    if vim.nonnil then
        vim.F.if_nil = vim.nonnil
    end
    -- Keep older plugin calls working without invoking deprecated wrappers.
    if vim.uri and vim.uri.from_buf then
        for name, legacy in pairs(uri_names) do
            vim[legacy] = M.uri[name]
        end
    end
    -- Snacks image placement still uses the old point-query signature.
    if vim.treesitter.get_captures then
        vim.treesitter.get_captures_at_pos = function(buf, row, col)
            return vim.treesitter.get_captures(buf, { row, col })
        end
    end
end

return M
