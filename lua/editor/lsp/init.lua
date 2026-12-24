local M = {}
local api = vim.api
local interactive_rename = require "editor.lsp.rename"
local signature = require "editor.lsp.signature"
local known, pending, suspended = {}, {}, {}
local wrapped = setmetatable({}, { __mode = "k" })

local function picker(name)
    return function()
        Snacks.picker[name]()
    end
end

local specs = {
    { "n", "gd", picker "lsp_definitions", "Definition", "textDocument/definition" },
    { "n", "gD", picker "lsp_declarations", "Declaration", "textDocument/declaration" },
    { "n", "<leader>cd", picker "lsp_type_definitions", "Type definition", "textDocument/typeDefinition" },
    { "n", "gr", picker "lsp_references", "References", "textDocument/references" },
    { "n", "gI", picker "lsp_implementations", "Implementation", "textDocument/implementation" },
    { "n", "K", vim.lsp.buf.hover, "Hover", "textDocument/hover" },
    { "n", "<leader>cr", interactive_rename, "Interactive Rename", "textDocument/rename" },
    { { "n", "x" }, "<leader>ca", vim.lsp.buf.code_action, "Code Action", "textDocument/codeAction" },
    { "n", "<leader>ck", vim.lsp.buf.signature_help, "Signature Help", "textDocument/signatureHelp" },
    { "n", "<leader>cx", vim.lsp.codelens.run, "Run code lens", "textDocument/codeLens" },
}

-- Neovim's global LSP defaults repeat the mappings above, and as long as any of
-- them exists, `gr` waits to see whether another key follows.
local defaults = {
    { "n", "gra" },
    { "x", "gra" },
    { "n", "gri" },
    { "n", "grn" },
    { "n", "grr" },
    { "n", "grt" },
    { "n", "grx" },
}

local function clients(buf)
    local result = {}
    for id, client in pairs(known[buf] or {}) do
        result[id] = client
    end
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
        result[client.id] = client
    end
    return result
end

local function present(buf, mode, lhs)
    lhs = lhs:gsub("<leader>", function()
        return vim.g.mapleader or "\\"
    end)
    for _, map in ipairs(api.nvim_buf_get_keymap(buf, mode)) do
        if vim.keycode(map.lhs) == vim.keycode(lhs) then
            return true
        end
    end
    return false
end

function M.refresh(buf, excluded)
    if not api.nvim_buf_is_valid(buf) then
        return
    end
    local map = require("editor.mappings").reset("editor.lsp:" .. buf)
    -- Adopt only Neovim's built-in hover default so capability removal clears it too.
    for _, binding in ipairs(api.nvim_buf_get_keymap(buf, "n")) do
        if binding.lhs == "K" and binding.desc == "vim.lsp.buf.hover()" and binding.callback then
            local source = debug.getinfo(binding.callback, "S").source
            if source == "@" .. vim.env.VIMRUNTIME .. "/lua/vim/lsp.lua" then
                vim.keymap.del("n", "K", { buffer = buf })
            end
        end
    end
    local attached = clients(buf)
    for id in pairs(excluded or {}) do
        attached[id] = nil
    end
    local function supports(method)
        for _, client in pairs(attached) do
            if type(client.supports_method) == "function" and client:supports_method(method, buf) then
                return true
            end
        end
        return false
    end
    if not require("editor.buffers").is_large(buf) then
        for _, spec in ipairs(specs) do
            if supports(spec[5]) then
                for _, mode in ipairs(type(spec[1]) == "table" and spec[1] or { spec[1] }) do
                    -- Preserve buffer-local user replacements.
                    if not present(buf, mode, spec[2]) then
                        map(mode, spec[2], spec[3], { buffer = buf, desc = spec[4], silent = true })
                    end
                end
            end
        end
    end
    signature.clear(buf)
    if require("editor.buffers").is_large(buf) then
        return
    end
    for _, client in pairs(attached) do
        if type(client.supports_method) == "function" and client:supports_method("textDocument/signatureHelp", buf) then
            signature.setup(client, buf)
            break
        end
    end
end

local function schedule(buf, excluded)
    local queued = pending[buf]
    pending[buf] = queued or {}
    if excluded then
        pending[buf][excluded] = true
    end
    if queued then
        return
    end
    vim.schedule(function()
        local skip = pending[buf]
        pending[buf] = nil
        if skip then
            M.refresh(buf, skip)
        end
    end)
end

local function watch(client)
    client.handlers = client.handlers or {}
    wrapped[client] = wrapped[client] or {}
    for _, method in ipairs({ "client/registerCapability", "client/unregisterCapability" }) do
        if not wrapped[client][method] or client.handlers[method] ~= wrapped[client][method] then
            local original = client.handlers[method] or vim.lsp.handlers[method]
            local handler = function(...)
                local result = original(...)
                for buf, attached in pairs(known) do
                    if attached[client.id] then
                        schedule(buf)
                    end
                end
                return result
            end
            wrapped[client][method] = handler
            client.handlers[method] = handler
        end
    end
end

function M.attach(client, buf)
    if require("editor.buffers").is_large(buf) then
        suspended[buf] = suspended[buf] or {}
        suspended[buf][client.id] = client
        vim.schedule(function()
            if api.nvim_buf_is_valid(buf) and require("editor.buffers").is_large(buf) then
                vim.lsp.buf_detach_client(buf, client.id)
            end
        end)
        return
    end
    if pending[buf] then
        pending[buf][client.id] = nil
    end
    known[buf] = known[buf] or {}
    known[buf][client.id] = client
    watch(client)
    M.refresh(buf)
end

function M.setup()
    for _, default in ipairs(defaults) do
        -- Remove only Neovim's own definition: a reload finds nothing, and a user's mapping stays.
        local map = vim.fn.maparg(default[2], default[1], false, true)
        if map.desc and map.desc:match "^vim%.lsp%." then
            vim.keymap.del(default[1], default[2])
        end
    end
    local group = api.nvim_create_augroup("CapabilityLspMappings", { clear = true })
    api.nvim_create_autocmd("LspAttach", {
        group = group,
        callback = function(args)
            local client = vim.lsp.get_client_by_id(args.data.client_id)
            if client then
                M.attach(client, args.buf)
            end
        end,
    })
    api.nvim_create_autocmd("LspDetach", {
        group = group,
        callback = function(args)
            local id = args.data.client_id
            if known[args.buf] then
                known[args.buf][id] = nil
            end
            schedule(args.buf, id)
        end,
    })
    api.nvim_create_autocmd("BufWipeout", {
        group = group,
        callback = function(args)
            require("editor.mappings").reset("editor.lsp:" .. args.buf)
            known[args.buf], pending[args.buf], suspended[args.buf] = nil, nil, nil
        end,
    })
    api.nvim_create_autocmd("User", {
        group = group,
        pattern = "BufferPolicyChanged",
        callback = function(args)
            local buf = args.data.buf
            if args.data.restricted then
                for _, client in pairs(clients(buf)) do
                    M.attach(client, buf)
                end
            else
                local previous = suspended[buf] or {}
                suspended[buf] = nil
                for id, client in pairs(previous) do
                    local running = vim.lsp.get_client_by_id(id)
                    if running and not running:is_stopped() then
                        if not vim.lsp.buf_is_attached(buf, id) then
                            vim.lsp.buf_attach_client(buf, id)
                        end
                    elseif client.config and client.name and vim.lsp.is_enabled(client.name) then
                        vim.lsp.start(vim.deepcopy(client.config), { bufnr = buf })
                    end
                end
            end
            M.refresh(buf)
        end,
    })
    for _, client in ipairs(vim.lsp.get_clients()) do
        for buf in pairs(client.attached_buffers or {}) do
            M.attach(client, buf)
        end
    end
end

return M
