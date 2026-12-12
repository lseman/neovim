local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
for _, plugin in ipairs({ "oil.nvim", "snacks.nvim" }) do
    local path = vim.fn.stdpath "data" .. "/lazy/" .. plugin
    assert(vim.fn.isdirectory(path) == 1, "Install " .. plugin .. " before running this test")
    vim.opt.rtp:prepend(path)
end
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local from, to = dir .. "/old.lua", dir .. "/new.lua"
local importer = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_name(importer, dir .. "/importer.lua")
local uri = vim.uri_from_bufnr(importer)
local order, enabled = {}, true
local filters = { { scheme = "file", pattern = { glob = "**/*.lua" } } }
local client = {
    offset_encoding = "utf-16",
    workspace_folders = { { uri = vim.uri_from_fname(dir) } },
    server_capabilities = {
        workspace = {
            fileOperations = {
                willRename = { filters = filters },
                didRename = { filters = filters },
            },
        },
    },
}
-- Oil uses colon methods; Snacks supports the native compatibility dot methods.
local function args(first, second, third)
    if first == client then
        return second, third
    end
    return first, second
end
client.supports_method = function(first, second)
    local method = args(first, second)
    return enabled and (method == "workspace/willRenameFiles" or method == "workspace/didRenameFiles")
end
client.request_sync = function(first, second, third)
    local method, params = args(first, second, third)
    assert(method == "workspace/willRenameFiles")
    assert(params.files[1].oldUri == vim.uri_from_fname(from) and params.files[1].newUri == vim.uri_from_fname(to))
    assert(vim.fn.filereadable(from) == 1 and vim.fn.filereadable(to) == 0)
    order[#order + 1] = "will"
    return {
        result = {
            changes = {
                [uri] = {
                    {
                        range = { start = { line = 0, character = 9 }, ["end"] = { line = 0, character = 12 } },
                        newText = "new",
                    },
                },
            },
        },
    }
end
client.notify = function(first, second, third)
    local method = args(first, second, third)
    assert(method == "workspace/didRenameFiles" and vim.fn.filereadable(to) == 1)
    order[#order + 1] = "did"
end
local get_clients = vim.lsp.get_clients
vim.lsp.get_clients = function(opts)
    return (not opts or not opts.method or client.supports_method(opts.method)) and { client } or {}
end
local oil = require "oil.lsp.workspace"
require "snacks"
local snacks = require "snacks.rename"
for _, kind in ipairs({ "oil", "snacks", "unsupported" }) do
    order = {}
    enabled = kind ~= "unsupported"
    vim.fn.delete(to)
    vim.fn.writefile({ "return {}" }, from)
    vim.api.nvim_buf_set_lines(importer, 0, -1, false, { 'require("old")' })
    local function rename()
        order[#order + 1] = "rename"
        if enabled then
            assert(vim.api.nvim_buf_get_lines(importer, 0, 1, false)[1] == 'require("new")')
        end
        assert(vim.fn.rename(from, to) == 0)
    end
    if kind == "oil" then
        assert(oil.will_rename_files({ [from] = to }, { timeout_ms = 1000 }))
        rename()
        oil.did_rename_files({ [from] = to })
    else
        snacks.on_rename_file(from, to, rename)
    end
    assert(vim.deep_equal(order, enabled and { "will", "rename", "did" } or { "rename" }))
end
assert(require("editor.lsp.capabilities").capabilities().workspace.fileOperations.willRename)
assert(require("plugins.navigation.oil")[1].opts.lsp_file_methods.enabled)
vim.lsp.get_clients = get_clients

-- An explorer drop moves open files: servers must see the old document close and the
-- new one open, and import edits they make to a moved file must reach the disk.
local events = {}
vim.cmd "filetype on"
vim.lsp.config("mover", {
    filetypes = { "lua" },
    cmd = function(dispatchers)
        local closing = false
        return {
            request = function(method, params, callback)
                if method == "initialize" then
                    callback(nil, {
                        capabilities = {
                            textDocumentSync = { openClose = true, change = 1 },
                            workspace = { fileOperations = { willRename = { filters = filters } } },
                        },
                    })
                elseif method == "workspace/willRenameFiles" then
                    local edit = {
                        range = { start = { line = 0, character = 0 }, ["end"] = { line = 0, character = 3 } },
                        newText = "new",
                    }
                    callback(nil, { changes = { [params.files[1].oldUri] = { edit } } })
                else
                    callback(nil, vim.NIL)
                end
                return true, 1
            end,
            notify = function(method, params)
                if method == "textDocument/didOpen" or method == "textDocument/didClose" then
                    events[#events + 1] = method:match "did%a+" .. " " .. vim.fs.basename(params.textDocument.uri)
                elseif method == "exit" then
                    dispatchers.on_exit(0, 0)
                end
                return true
            end,
            is_closing = function()
                return closing
            end,
            terminate = function()
                closing = true
            end,
        }
    end,
})
vim.lsp.enable "mover"
vim.fn.mkdir(dir .. "/sub", "p")
local source, moved = dir .. "/source.lua", dir .. "/sub/source.lua"
vim.fn.writefile({ "old" }, source)
vim.cmd.edit(source)
local buf = vim.api.nvim_get_current_buf()
assert(
    vim.wait(2000, function()
        return #events == 1
    end),
    "the test server did not attach"
)
vim.cmd.enew()
assert(require("features.explorer.move").move(source, moved))
assert(
    vim.wait(2000, function()
        return #events == 3
    end),
    vim.inspect(events)
)
assert(
    vim.deep_equal(events, { "didOpen source.lua", "didClose source.lua", "didOpen source.lua" }),
    vim.inspect(events)
)
assert(vim.api.nvim_buf_get_name(buf) == vim.uv.fs_realpath(moved), "a hidden buffer keeps its number")
assert(not vim.bo[buf].modified and vim.fn.readfile(moved)[1] == "new", "the server's edit is saved with the file")
assert(#vim.lsp.get_clients({ bufnr = buf }) == 1 and vim.fn.bufnr(source) == -1)
vim.lsp.enable("mover", false)
vim.fn.delete(dir, "rf")
print "PASS: real Oil/Snacks rename hooks apply native import edits before renaming and notify afterward; unsupported clients are skipped; moved buffers reattach"
