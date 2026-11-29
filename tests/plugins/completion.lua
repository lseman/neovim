local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local caps = require("editor.lsp.capabilities").capabilities()
assert(not package.loaded["blink.cmp"] and not package.loaded.luasnip)
for _, name in ipairs({ "blink.lib", "blink.cmp" }) do
    local path = vim.fn.stdpath "data" .. "/lazy/" .. name
    assert(vim.fn.isdirectory(path) == 1, "Install " .. name .. " before running this test")
    vim.opt.rtp:prepend(path)
end
local blink = require "blink.cmp"
local expected = blink.get_lsp_capabilities({}, true)
expected.workspace.fileOperations.willRename = true
expected.workspace.fileOperations.didRename = true
assert(
    vim.deep_equal(caps, expected),
    "completion capabilities must match the pinned Blink contract, including native defaults"
)
assert(not package.loaded["blink.cmp.completion"], "capability comparison does not initialize completion UI")
local spec = require "plugins.editor.completion"
assert(vim.tbl_contains(spec.event, "InsertEnter") and vim.tbl_contains(spec.event, "CmdlineEnter"))
local copy = require("editor.lsp.capabilities").capabilities()
caps.textDocument.completion.completionItem.snippetSupport = false
assert(copy.textDocument.completion.completionItem.snippetSupport, "capabilities are fresh per caller")
print "PASS: capabilities match pinned Blink without loading completion during LSP configuration"
