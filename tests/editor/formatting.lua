local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/conform.nvim")
local api = vim.api
local policy = require "editor.format"
local spec = require "plugins.lsp.conform"
local buf = api.nvim_get_current_buf()
vim.bo.filetype = "python"
for _, mode in ipairs({ "save", "manual", "range" }) do
    local decision = policy.decision(buf, mode)
    assert(decision.allowed and decision.options.lsp_format == "never")
end
vim.g.disable_autoformat, vim.b.disable_autoformat = true, true
assert(not policy.decision(buf, "save").allowed)
assert(policy.decision(buf, "manual").allowed, "autoformat toggles do not disable explicit formatting")
vim.g.disable_autoformat, vim.b.disable_autoformat = false, false
vim.b.large_file = true
assert(not policy.decision(buf, "manual").allowed and not policy.decision(buf, "range").allowed)
assert(policy.decision(buf, "manual", true).allowed)
vim.b.large_file = false
api.nvim_buf_set_name(buf, "/tmp/node_modules/package/vendor.py")
assert(not policy.decision(buf, "save").allowed and not policy.decision(buf, "manual").allowed)
assert(policy.decision(buf, "manual", true).allowed)
local temp = vim.fn.tempname()
vim.fn.mkdir(temp, "p")
api.nvim_buf_set_name(buf, temp .. "/main.lua")
vim.bo.filetype = "sql"
assert(not policy.decision(buf, "save").allowed and policy.decision(buf, "manual").allowed)
vim.bo.buftype = "nofile"
assert(not policy.decision(buf, "manual", true).allowed, "force never formats utility buffers")
vim.bo.buftype, vim.bo.filetype = "", "lua"
local binary = temp .. "/formatter"
vim.fn.writefile({ "#!/bin/sh", "sed 's/old/new/g'" }, binary)
vim.fn.setfperm(binary, "rwx------")
spec.opts.formatters.stylua = { command = binary }
spec.config(nil, spec.opts)
api.nvim_buf_set_lines(buf, 0, -1, false, { "old", "old", "untouched" })
vim.cmd "1,2FormatRange"
assert(
    vim.wait(3000, function()
        return api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "new"
    end),
    "range formatting runs through real Conform"
)
assert(api.nvim_buf_get_lines(buf, 2, 3, false)[1] == "untouched")
api.nvim_buf_set_lines(buf, 0, 1, false, { "old" })
vim.b.large_file = true
vim.cmd "Format"
vim.wait(20)
assert(api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "old")
vim.cmd "Format!"
assert(vim.wait(3000, function()
    return api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "new"
end))
local info = table.concat(policy.info(), "\n")
assert(info:find(binary, 1, true) and info:find("size limits", 1, true) and info:find("[selected] stylua", 1, true))
vim.fn.delete(temp, "rf")
print "PASS: shared save/manual/range policy, Python fallback, toggle semantics, force boundaries, real Conform formatting, and policy explanations"
