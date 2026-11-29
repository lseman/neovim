local M = {}
local interactive_rename = require "plugins.lsp.interactive-rename"
local signature = require "plugins.lsp.signature"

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

function M.attach(client, bufnr)
    if require("config.buffer").is_large(bufnr) then
        vim.schedule(function()
            if vim.api.nvim_buf_is_valid(bufnr) then
                vim.lsp.buf_detach_client(bufnr, client.id)
            end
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

return M
