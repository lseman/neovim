local M = {}

function M.setup()
    local map = require("editor.mappings").reset "config.python"
    local runner = require "features.python"
    runner.setup({
        python_cmd = "python3",
        auto_save = true,
        notify = true,
        clear_terminal = true,
    })

    map("n", "<leader>pr", runner.run_file, {
        desc = "Run Python file",
    })
    map("n", "<leader>pa", runner.run_with_args, {
        desc = "Run with args",
    })
    map("n", "<leader>pn", function()
        runner.run_test()
    end, {
        desc = "Run test at cursor",
    })
    map("n", "<leader>pN", function()
        runner.run_test "file"
    end, {
        desc = "Run tests in file",
    })
    map("n", "<leader>pi", runner.run_interactive, {
        desc = "Python interactive",
    })
    map("n", "<leader>pt", runner.toggle_terminal, {
        desc = "Toggle Python terminal",
    })
    map("n", "<leader>pR", runner.repeat_last, {
        desc = "Repeat last run",
    })
    map("n", "<leader>ph", runner.run_from_history, {
        desc = "Run from history",
    })
end

return M
