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

local function setup_user_commands()
    vim.api.nvim_create_user_command("KeymapsExport", function(args)
        require("editor.keymap_export").write(args.args ~= "" and args.args or "KEYMAPS.md")
    end, { nargs = "?", complete = "file", desc = "Export live global and current-buffer mappings" })
    vim.api.nvim_create_user_command("ConfigHealth", function()
        vim.cmd.checkhealth "config"
    end, { desc = "Check configuration dependencies" })

    vim.api.nvim_create_user_command("HealthCheck", function()
        vim.cmd "ConfigHealth"
    end, {
        desc = "Show configuration health status",
    })

    vim.api.nvim_create_user_command("Rconf", function()
        require("config.reload").reload()
    end, {
        desc = "Reload editor configuration",
    })

    map("n", "<leader>ch", "<cmd>ConfigHealth<CR>", {
        desc = "Config health",
    })
end

function M.setup()
    map = require("editor.mappings").reset "config.workflows"
    setup_runner_maps()
    setup_user_commands()
end

return M
