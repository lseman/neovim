local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local policy = require "editor.buffers"
policy.large_file_bytes, policy.treesitter_bytes, policy.max_lines, policy.max_average_line = 100, 50, 100, 80
local buf = api.nvim_get_current_buf()
vim.bo.filetype, vim.bo.undofile, vim.wo.foldmethod = "python", true, "expr"
local started, stopped = 0, 0
package.loaded["nvim-treesitter"] = {}
vim.treesitter.start = function(b)
    started = started + 1
    vim.b[b].ts_highlight = true
end
vim.treesitter.stop = function(b)
    stopped = stopped + 1
    vim.b[b].ts_highlight = false
end
vim.b[buf].ts_highlight = true
vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
vim.bo.swapfile = true
policy.setup()
local attached, running, restarted = true, true, 0
local client = {
    id = 71,
    name = "test_policy",
    config = { name = "test_policy", cmd = { "test-policy" } },
    server_capabilities = {},
    is_stopped = function()
        return false
    end,
    supports_method = function(_, method)
        return method == "textDocument/definition"
    end,
}
vim.lsp.get_clients = function(opts)
    return opts and opts.bufnr == buf and attached and { client } or {}
end
vim.lsp.get_client_by_id = function()
    return running and client or nil
end
vim.lsp.buf_is_attached = function()
    return attached
end
vim.lsp.buf_detach_client = function(b, id)
    attached = false
    api.nvim_exec_autocmds("LspDetach", { buffer = b, data = { client_id = id } })
end
vim.lsp.buf_attach_client = function(b, id)
    attached = true
    api.nvim_exec_autocmds("LspAttach", { buffer = b, data = { client_id = id } })
end
vim.lsp.is_enabled = function()
    return true
end
vim.lsp.start = function(config, opts)
    assert(config.name == client.name and opts.bufnr == buf)
    restarted = restarted + 1
end
require("editor.lsp").setup()
require("editor.lsp").attach(client, buf)
api.nvim_buf_set_lines(buf, 0, -1, false, { string.rep("x", 60) })
policy.refresh(buf)
assert(
    not policy.inspect(buf).restricted and not policy.inspect(buf).treesitter and attached,
    "Tree-sitter has a lower size limit"
)
assert(vim.bo.indentexpr == "" and vim.bo.undofile)
api.nvim_buf_set_lines(buf, 0, -1, false, { string.rep("x", 90) })
policy.refresh(buf)
assert(policy.inspect(buf).reasons[1] == "average line length")
assert(
    vim.wait(100, function()
        return not attached
    end),
    "long lines suspend LSP"
)
assert(not vim.bo.swapfile, "large buffers must disable swap")
assert(vim.bo.filetype == "python" and vim.wo.foldmethod == "manual" and not vim.bo.undofile)
assert(require "config.completion"().enabled() == false)
assert(require("editor.format").decision(buf, "manual").allowed == false)
policy.setup()
api.nvim_buf_set_lines(buf, 0, -1, false, { "small" })
policy.refresh(buf)
assert(attached and not policy.is_large(buf) and not vim.b[buf].large_file)
assert(vim.bo.swapfile, "small buffers must restore swap")
assert(vim.bo.undofile and vim.wo.foldmethod == "expr" and vim.bo.indentexpr:find("treesitter", 1, true))
assert(started == 1 and stopped > 0)
assert(require "config.completion"().enabled() and require("editor.format").decision(buf, "manual").allowed)
api.nvim_buf_set_lines(buf, 0, -1, false, { string.rep("x", 60), string.rep("y", 60) })
policy.refresh(buf)
assert(policy.inspect(buf).reasons[1] == "content size")
vim.wait(30, function()
    return false
end)
running = false
api.nvim_buf_set_lines(buf, 0, -1, false, { "small again" })
policy.refresh(buf)
assert(restarted == 1, "an enabled server whose old client exited restarts on recovery")
local changes = api.nvim_get_autocmds({ group = "BufferResourcePolicy" })
policy.setup()
assert(#api.nvim_get_autocmds({ group = "BufferResourcePolicy" }) == #changes)
api.nvim_buf_set_lines(buf, 0, -1, false, vim.fn["repeat"]({ "" }, 101))
assert(vim.tbl_contains(policy.inspect(buf).reasons, "line count"))
-- Disk size never substitutes for displayed content in a converted notebook.
local path = vim.fn.tempname() .. ".ipynb"
vim.fn.writefile({ string.rep("x", 1000) }, path)
api.nvim_buf_set_name(buf, path)
api.nvim_buf_set_lines(buf, 0, -1, false, { "# Converted notebook" })
policy.refresh(buf)
assert(not policy.is_large(buf))
vim.fn.delete(path)
print "PASS: shared content limits, notebook measurement, completion/formatting guards, option restoration, and LSP recovery"
