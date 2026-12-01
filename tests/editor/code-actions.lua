-- Run: nvim --headless -u NONE -i NONE -l tests/editor/code-actions.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local buf = api.nvim_get_current_buf()
api.nvim_buf_set_name(buf, "/tmp/code-actions.py")
api.nvim_buf_set_lines(buf, 0, -1, false, { "😀 first second", "next line" })
api.nvim_win_set_cursor(0, { 1, 0 })
local clients = {}
local protocol = {}
for id = 1, 2 do
    clients[id] = { id = id, offset_encoding = "utf-16", _provider_foreach = function() end }
    protocol[id] = {
        range = { start = { line = 0, character = 3 }, ["end"] = { line = 0, character = 8 } },
        message = "client " .. id,
        code = "rule-" .. id,
    }
    vim.diagnostic.set(vim.lsp.diagnostic.get_namespace(id), buf, {
        {
            lnum = 0,
            col = 5,
            end_lnum = 0,
            end_col = 10,
            message = protocol[id].message,
            user_data = { lsp = protocol[id] },
        },
        { lnum = 1, col = 0, message = "other line", user_data = { lsp = { message = "other line" } } },
    })
end
local get_clients, request_all = vim.lsp.get_clients, vim.lsp.buf_request_all
vim.lsp.get_clients = function()
    return clients
end
local requests = {}
vim.lsp.buf_request_all = function(source, method, params)
    assert(source == buf and method == "textDocument/codeAction")
    for _, client in ipairs(clients) do
        requests[client.id] = params(client)
    end
end
-- Exercise Neovim's real request construction, rather than mocking code_action.
require("editor.actions").line_code_action()
for id = 1, 2 do
    local params = requests[id]
    assert(params and params.range.start.line == 0 and params.range.start.character == 0)
    assert(vim.deep_equal(params.context.diagnostics, { protocol[id] }), "only this client's line diagnostics reach it")
    assert(params.context.diagnostics[1].lnum == nil, "internal Neovim diagnostic fields must not be sent")
end
vim.lsp.get_clients, vim.lsp.buf_request_all = get_clients, request_all
print "PASS: native code-action requests use whole-line ranges and per-client protocol diagnostics"
