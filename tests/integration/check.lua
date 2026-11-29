-- Ex errors in +luafile do not reliably affect Neovim's exit status; propagate them.
local ok, err = xpcall(function()
    assert(vim.v.errmsg == "", vim.v.errmsg)
    dofile(assert(vim.env.STARTUP_CHECK))
    vim.wait(100)
    assert(#vim.g.startup_test_errors == 0, table.concat(vim.g.startup_test_errors, "\n"))
    assert(vim.v.errmsg == "", vim.v.errmsg)
end, debug.traceback)
if not ok then
    vim.api.nvim_err_writeln(tostring(err))
    vim.cmd.cquit()
end
