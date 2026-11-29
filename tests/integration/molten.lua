local dir = assert(vim.env.MOLTEN_SMOKE_DIR)
local marker = vim.fs.joinpath(dir, "result.txt")
local kernel_name = vim.env.MOLTEN_KERNEL or "python3"
local ready
vim.api.nvim_create_autocmd("User", {
    pattern = "MoltenKernelReady",
    callback = function(event)
        ready = event.data.kernel_id
    end,
})
local function wait_for(check, message)
    assert(vim.wait(30000, check, 50), message)
end
local function evaluate(kernel, code, expected)
    vim.fn.delete(marker)
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { code })
    vim.cmd.MoltenEvaluateLine(kernel)
    wait_for(function()
        return vim.fn.filereadable(marker) == 1 and vim.fn.readfile(marker)[1] == expected
    end, "Cell did not write expected result: " .. expected)
end
vim.cmd.edit(vim.fs.joinpath(dir, "smoke.py"))
vim.cmd.MoltenInit(kernel_name)
wait_for(function()
    return ready ~= nil
end, "Molten kernel did not become ready")
local kernel = ready
wait_for(function()
    return require("editor.statusline").kernel():find(kernel, 1, true) ~= nil
end, "Statusline did not cache the real kernel")
local output = "from pathlib import Path; Path(" .. vim.json.encode(marker) .. ").write_text("
evaluate(kernel, "smoke_value = 42; " .. output .. "str(smoke_value))", "42")

local restarted = false
require("features.notebooks.kernel").restart(function(id)
    assert(id == kernel)
    restarted = true
end)
wait_for(function()
    return restarted
end, "Kernel restart did not become ready")
evaluate(kernel, output .. "str('smoke_value' in globals()))", "False")
vim.cmd.MoltenDeinit()
wait_for(function()
    return not require("editor.statusline").kernel():find(kernel, 1, true)
end, "Statusline retained a deinitialized kernel")
print "PASS: real Molten kernel startup, cell execution, restart, and cleared kernel state"
