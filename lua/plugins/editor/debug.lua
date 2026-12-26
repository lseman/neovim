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
        {
            "<leader>DB",
            function()
                vim.ui.input({ prompt = "Break when: " }, function(condition)
                    if condition and condition ~= "" then
                        require("dap").set_breakpoint(condition)
                    end
                end)
            end,
            desc = "Conditional breakpoint",
        },
        { "<leader>Dc", "<cmd>DapContinue<CR>", desc = "Start or continue debugging" },
        { "<leader>Dn", "<cmd>DapStepOver<CR>", desc = "Step over" },
        { "<leader>Di", "<cmd>DapStepInto<CR>", desc = "Step into" },
        { "<leader>Do", "<cmd>DapStepOut<CR>", desc = "Step out" },
        { "<leader>Dx", "<cmd>DapTerminate<CR>", desc = "Stop debugging" },
        {
            "<leader>DC",
            function()
                require("dap").run_to_cursor()
            end,
            desc = "Run to cursor",
        },
        {
            "<leader>Dl",
            function()
                require("dap").run_last()
            end,
            desc = "Repeat last debug session",
        },
        {
            "<leader>Dt",
            function()
                require("features.debug").python_test()
            end,
            desc = "Debug Python test at cursor",
        },
        {
            "<leader>Du",
            function()
                require("dap").up()
            end,
            desc = "Go to calling frame",
        },
        {
            "<leader>Dd",
            function()
                require("dap").down()
            end,
            desc = "Go to called frame",
        },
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
        require("features.debug").setup()
    end,
}
