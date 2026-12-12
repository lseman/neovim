local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local compat = require "config.compat"
compat.setup()
compat.setup()
local deprecated = vim.deprecate
vim.deprecate = function(name)
    error("unexpected deprecated call: " .. name)
end
local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_name(buf, vim.fn.tempname() .. " space.py")
local name = vim.api.nvim_buf_get_name(buf)
local uri = compat.uri.from_buf(buf)
assert(compat.uri.to_fname(uri) == name)
assert(compat.uri.from_fname(name) == uri)
assert(compat.uri.to_buf(uri) == buf)
assert(compat.uri.decode(compat.uri.encode "a b") == "a b")
assert(vim.F.if_nil(nil, false, true) == false)
assert(vim.uri_from_bufnr(buf) == uri)
assert(vim.uri_to_fname(uri) == name)
if vim.treesitter.get_captures then
    local get_captures = vim.treesitter.get_captures
    local captures = { { metadata = { conceal_lines = "" } } }
    vim.treesitter.get_captures = function(target, pos)
        assert(target == buf and vim.deep_equal(pos, { 2, 7 }), "point-query coordinates must be preserved")
        return captures
    end
    assert(vim.treesitter.get_captures_at_pos(buf, 2, 7) == captures, "capture metadata must be preserved")
    vim.treesitter.get_captures = get_captures
end
vim.deprecate = deprecated
print "PASS: URI, nil, and Tree-sitter compatibility preserves values without deprecated wrappers"
