local scopes, watch
local function widgets()
    return require "dap.ui.widgets"
end

return {
    "mfussenegger/nvim-dap",
    cmd = {
        "DapContinue",
        "DapToggleBreakpoint",
        "DapClearBreakpoints",
        "DapToggleRepl",
        "DapStepOver",
        "DapStepInto",
        "DapStepOut",
        "DapTerminate",
        "DapPause",
        "DapEval",
    },
    keys = {
        { "<leader>Db", "<cmd>DapToggleBreakpoint<CR>", desc = "Toggle breakpoint" },
        { "<leader>Dc", "<cmd>DapContinue<CR>", desc = "Start or continue debugging" },
        { "<leader>Dn", "<cmd>DapStepOver<CR>", desc = "Step over" },
        { "<leader>Di", "<cmd>DapStepInto<CR>", desc = "Step into" },
        { "<leader>Do", "<cmd>DapStepOut<CR>", desc = "Step out" },
        { "<leader>Dx", "<cmd>DapTerminate<CR>", desc = "Stop debugging" },
        { "<leader>Dr", "<cmd>DapToggleRepl<CR>", desc = "Toggle debug REPL" },
        {
            "<leader>Dh",
            function()
                widgets().hover()
            end,
            desc = "Inspect expression",
        },
        {
            "<leader>Dv",
            function()
                scopes = scopes or widgets().sidebar(widgets().scopes)
                scopes.toggle()
            end,
            desc = "Toggle debug variables",
        },
        {
            "<leader>Dw",
            function()
                -- event_stopped arrives before the new frame is available for evaluation.
                if not watch then
                    local expression = vim.tbl_extend("force", widgets().expression, { refresh_listener = "scopes" })
                    watch = widgets().sidebar(expression)
                end
                watch.toggle()
            end,
            desc = "Toggle watch under cursor",
        },
    },
    config = function()
        local dap = require "dap"
        local function context()
            return require("features.python.context").resolve(0)
        end
        dap.adapters.python = function(callback, config)
            -- The adapter can live outside the project's Python environment.
            local managed = vim.fs.joinpath(vim.fn.stdpath "data", "notebook-python")
            local bridge = vim.fs.joinpath(managed, "bin", "python")
            local python = vim.g.debugpy_python
            if
                not python
                and vim.fn.executable(bridge) == 1
                and vim.fn.globpath(managed, "lib/python*/site-packages/debugpy/adapter/__main__.py") ~= ""
            then
                python = bridge
            end
            callback({
                type = "executable",
                command = python or config.pythonPath or context().executable,
                args = { "-m", "debugpy.adapter" },
            })
        end
        dap.configurations.python = {
            {
                type = "python",
                request = "launch",
                name = "Python: current file",
                program = "${file}",
                cwd = function()
                    return context().root
                end,
                pythonPath = function()
                    return context().executable
                end,
                console = "internalConsole",
                justMyCode = true,
            },
        }
    end,
}
