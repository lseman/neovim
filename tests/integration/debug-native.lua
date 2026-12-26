-- Needs GDB 14+ with Python support and a C++ compiler.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/nvim-dap")
require("config.compat").setup()
require("plugins.editor.debug").config()
local dap = require "dap"
local temp = vim.fn.tempname() .. " native project"
vim.fn.mkdir(temp, "p")
temp = assert(vim.uv.fs_realpath(temp))
vim.fn.writefile(
    { "int main(int argc, char **) {", "  int value = 40;", "  value += argc;", "  return value - 42;", "}" },
    temp .. "/main.cpp"
)
local build = vim.system({ "c++", "-g", "-O0", "main.cpp", "-o", "main" }, { cwd = temp, text = true }):wait()
assert(build.code == 0, build.stderr)
local ok, err = pcall(function()
    vim.cmd.edit(vim.fn.fnameescape(temp .. "/main.cpp"))
    vim.t.project_root = temp
    local config = vim.deepcopy(dap.configurations.cpp[2])
    assert(config.cwd() == temp)
    config.program = temp .. "/main"
    config.args = { "one argument" }
    vim.api.nvim_win_set_cursor(0, { 4, 0 })
    dap.set_breakpoint "value == 42"
    dap.run(config)
    assert(
        vim.wait(15000, function()
            local session = dap.session()
            return session and session.current_frame and session.current_frame.line == 4
        end, 20),
        "conditional breakpoint did not pause"
    )
    local result
    dap.session():request("evaluate", { expression = "value", frameId = dap.session().current_frame.id }, function(_, r)
        result = r and r.result
    end)
    assert(vim.wait(5000, function()
        return result == "42"
    end))
    dap.continue()
    assert(vim.wait(5000, function()
        return not dap.session()
    end))
end)
if dap.session() then
    dap.terminate()
end
vim.fn.delete(temp, "rf")
assert(ok, err)
print "PASS: native debugger, arguments, conditional breakpoint, evaluation and exit"
