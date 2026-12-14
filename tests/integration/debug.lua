-- Run with the same debugpy-enabled environment used by tests/run --notebook.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/nvim-dap")
require("config.compat").setup()
local spec = require "plugins.editor.debug"
spec.config()
local dap = require "dap"
local temp = vim.fn.tempname() .. " debug project"
vim.fn.mkdir(temp, "p")
temp = assert(vim.uv.fs_realpath(temp))
local python = vim.env.NOTEBOOK_PYTHON or vim.fn.stdpath "data" .. "/notebook-python/bin/python"
assert(vim.uv.fs_symlink(vim.fs.dirname(vim.fs.dirname(python)), temp .. "/.venv", { dir = true }))
vim.fn.writefile({}, temp .. "/pyproject.toml")
vim.fn.writefile({ "value = 40", "value += 2", "print(value)" }, temp .. "/test.py")
local ok, err = pcall(function()
    vim.cmd.edit(vim.fn.fnameescape(temp .. "/test.py"))
    vim.bo.filetype = "python"
    local config = dap.configurations.python[1]
    assert(config.cwd() == temp and vim.startswith(config.pythonPath(), temp .. "/.venv/"))
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    dap.toggle_breakpoint()
    dap.run(config)
    local function paused(line)
        assert(
            vim.wait(15000, function()
                local s = dap.session()
                return s and s.current_frame and s.current_frame.line == line
            end, 20),
            "did not pause on line " .. line
        )
    end
    paused(2)
    local function toggle(key)
        for _, binding in ipairs(spec.keys) do
            if binding[1] == key then
                return binding[2]()
            end
        end
        error("missing shortcut " .. key)
    end
    local function sidebar_contains(text)
        return vim.wait(3000, function()
            for _, win in ipairs(vim.api.nvim_list_wins()) do
                local buf = vim.api.nvim_win_get_buf(win)
                if buf ~= vim.api.nvim_get_current_buf() then
                    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
                    if table.concat(lines, " "):find(text, 1, true) then
                        return true
                    end
                end
            end
        end)
    end
    toggle "<leader>Dv"
    assert(sidebar_contains "value", "missing debug variable")
    toggle "<leader>Dv"
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    toggle "<leader>Dw"
    assert(sidebar_contains "40", "watch did not show initial value")
    dap.step_over()
    paused(3)
    assert(sidebar_contains "42", "watch did not refresh")
    toggle "<leader>Dw"
    local result
    dap.session()
        :request("evaluate", { expression = "value", frameId = dap.session().current_frame.id }, function(_, response)
            result = response and response.result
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
print "PASS: Python debugger, project venv, breakpoint, step, evaluation and exit"
