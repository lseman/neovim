local M = {}
local map

local function setup_runner_maps()
    local runner = require "features.python"
    runner.setup({
        python_cmd = "python3",
        auto_save = true,
        notify = true,
        clear_terminal = true,
    })

    map("n", "<leader>py", runner.run_file, {
        desc = "Run Python file",
    })
    map("n", "<leader>pa", runner.run_with_args, {
        desc = "Run with args",
    })
    map("n", "<leader>pi", runner.run_interactive, {
        desc = "Python interactive",
    })
    map("n", "<leader>pt", runner.toggle_terminal, {
        desc = "Toggle Python terminal",
    })
    map("n", "<leader>pr", runner.repeat_last, {
        desc = "Repeat last run",
    })
    map("n", "<leader>ph", runner.run_from_history, {
        desc = "Run from history",
    })
end

function M.setup()
    map = require("editor.mappings").reset "config.workflows"
    setup_runner_maps()
end

return M
