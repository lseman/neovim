local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local buf = api.nvim_get_current_buf()
local policy = require "editor.buffers"
policy.treesitter_bytes, policy.large_file_bytes = 50, 100
vim.treesitter.stop = function() end
local get_clients, lsp = vim.lsp.get_clients, false
vim.lsp.get_clients = function(opts)
    return opts and opts.bufnr == buf and lsp and { {} } or {}
end
local function content(text)
    api.nvim_buf_set_lines(buf, 0, -1, false, { text })
    policy.refresh(buf)
end
vim.wo.foldmethod = "expr"
policy.setup()
require("editor.folding").setup()
assert(vim.wo.foldexpr == "v:lua.vim.treesitter.foldexpr()")
content(string.rep("x", 60))
assert(not policy.is_large(buf) and vim.wo.foldmethod == "expr" and vim.wo.foldexpr == "0")
lsp = true
api.nvim_exec_autocmds("LspAttach", { buffer = buf, data = { client_id = 1 } })
assert(vim.wait(100, function()
    return vim.wo.foldexpr == "v:lua.vim.lsp.foldexpr()"
end))
lsp = false
api.nvim_exec_autocmds("LspDetach", { buffer = buf, data = { client_id = 1 } })
assert(vim.wait(100, function()
    return vim.wo.foldexpr == "0"
end))
content "small"
assert(vim.wo.foldmethod == "expr" and vim.wo.foldexpr == "v:lua.vim.treesitter.foldexpr()")
content(string.rep("x", 110))
assert(vim.wo.foldmethod == "manual")
content(string.rep("x", 60))
assert(vim.wo.foldmethod == "expr" and vim.wo.foldexpr == "0")
content "small"
assert(vim.wo.foldexpr == "v:lua.vim.treesitter.foldexpr()")
vim.wo.foldmethod = "marker"
content(string.rep("x", 60))
assert(vim.wo.foldmethod == "marker", "the expression guard must not replace a user fold method")
vim.lsp.get_clients = get_clients
print "PASS: Tree-sitter folding threshold, LSP fallback/attach/detach, size recovery, and user fold methods"
