local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
vim.o.hidden = false
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local path = dir .. "/notebook.qmd"
vim.fn.writefile({ "saved" }, path)
vim.cmd.edit(vim.fn.fnameescape(path))
local source = api.nvim_get_current_buf()
local exits, errors = {}, {}
vim.fn.jobstart = function(_, opts)
    exits[#exits + 1] = opts.on_exit
    api.nvim_buf_set_name(0, "term://preview-test/" .. #exits)
    vim.bo.buftype = "nofile"
    return #exits
end
vim.notify = function(message, level)
    if level == vim.log.levels.ERROR then
        errors[#errors + 1] = message
    end
end
QuartoConfig = { closePreviewOnExit = true }
local preview = require "features.notebooks.preview"
api.nvim_buf_set_lines(source, 0, -1, false, { "unsaved" })
preview.open()
local output = vim.b[source].quartoOutputBuf
local ok, err = pcall(vim.cmd.q)
assert(not ok and tostring(err):find("E37", 1, true))
assert(api.nvim_get_current_buf() == source and api.nvim_buf_is_valid(output), "a failed quit preserves the preview")
vim.bo[source].modified = false
vim.cmd.split()
vim.cmd.q()
vim.wait(30, function()
    return false
end)
assert(api.nvim_buf_is_valid(output), "closing one of multiple notebook windows preserves the preview")
vim.cmd.q()
assert(
    vim.wait(100, function()
        return not api.nvim_buf_is_valid(output)
    end),
    "closing the final notebook window cleans up its preview"
)
assert(vim.b[source].quartoOutputBuf == nil)
exits[1](1, 129)
vim.wait(20, function()
    return false
end)
assert(#errors == 0, "intentional preview closure is not reported as a process failure")

vim.cmd.edit(vim.fn.fnameescape(path))
preview.open()
output = vim.b[source].quartoOutputBuf
api.nvim_buf_delete(output, { force = true })
assert(vim.b[source].quartoOutputBuf == nil, "explicit preview close clears its handle")
preview.open()
output = vim.b[source].quartoOutputBuf
api.nvim_buf_delete(source, { force = true })
assert(
    vim.wait(100, function()
        return not api.nvim_buf_is_valid(output)
    end),
    "deleting the source still closes its preview"
)
for _, autocmd in ipairs(api.nvim_get_autocmds({ event = "WinClosed" })) do
    assert(not (autocmd.group_name or ""):find("ProjectQuartoPreview", 1, true), "preview callbacks are cleaned up")
end
vim.fn.delete(dir, "rf")
print "PASS: aborted quits, shared notebook windows, successful closure, explicit preview close, and lifecycle cleanup"
