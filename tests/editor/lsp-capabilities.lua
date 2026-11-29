local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.g.mapleader = " "
local api = vim.api
local clients = {}
vim.lsp.get_clients = function()
    return clients
end
local lsp = require "editor.lsp"
lsp.setup()
local buf = api.nvim_get_current_buf()
local function has(key)
    for _, map in ipairs(api.nvim_buf_get_keymap(buf, "n")) do
        if map.lhs == key then
            return map
        end
    end
end
local calls = 0
local function client(id, methods)
    return {
        id = id,
        server_capabilities = {},
        supports_method = function(_, method)
            return methods[method] == true
        end,
        handlers = {
            ["client/registerCapability"] = function()
                calls = calls + 1
            end,
            ["client/unregisterCapability"] = function()
                calls = calls + 1
            end,
        },
    }
end
local methods = { ["textDocument/definition"] = true, ["textDocument/hover"] = true }
local a = client(1, methods)
local b = client(2, { ["textDocument/hover"] = true })
local copilot = client(3, { ["textDocument/inlineCompletion"] = true })
lsp.attach(copilot, buf)
assert(not has "gd" and not has "K", "inline completion provides no navigation shortcuts")
vim.lsp._set_defaults(a, buf)
assert(has("K").desc == "vim.lsp.buf.hover()")
lsp.attach(a, buf)
assert(has("K").desc == "Hover", "native hover default is adopted")
lsp.attach(b, buf)
assert(has "gd" and has "K" and not has "gD", "union only installs supported methods")
methods["textDocument/definition"] = false
a.handlers["client/unregisterCapability"]()
vim.wait(100, function()
    return not has "gd"
end)
assert(not has "gd" and has "K" and calls == 1)
methods["textDocument/definition"] = true
a.handlers["client/registerCapability"]()
vim.wait(100, function()
    return has "gd" ~= nil
end)
assert(has "gd" and calls == 2)
local custom = function() end
vim.keymap.set("n", "gd", custom, { buffer = buf })
api.nvim_exec_autocmds("LspDetach", { buffer = buf, data = { client_id = 1 } })
vim.wait(30, function()
    return false
end)
assert(has "K" and has("gd").callback == custom, "another hover provider and custom mapping survive")
api.nvim_exec_autocmds("LspDetach", { buffer = buf, data = { client_id = 2 } })
vim.wait(100, function()
    return not has "K"
end)
assert(not has "K" and has("gd").callback == custom)
lsp.setup()
lsp.attach(a, buf)
a.handlers["client/registerCapability"]()
assert(calls == 3, "reload does not nest handlers")
api.nvim_exec_autocmds("LspDetach", { buffer = buf, data = { client_id = a.id } })
lsp.attach(a, buf)
vim.wait(30, function()
    return false
end)
assert(has "K", "a rapid reattach cancels stale queued detach exclusions")
api.nvim_buf_delete(buf, { force = true })
vim.wait(30, function()
    return false
end)
print "LSP capability checks passed"
