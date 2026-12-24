return function(runner)
    vim.api.nvim_create_user_command("PyRun", function(args)
        runner.run_file(args.args ~= "" and args.args or nil)
    end, {
        nargs = "?",
        complete = "file",
    })

    vim.api.nvim_create_user_command("PyRunArgs", function()
        runner.run_with_args()
    end, {})
    vim.api.nvim_create_user_command("PyRunLine", runner.run_line, {})
    vim.api.nvim_create_user_command("PyRunSelection", runner.run_selection, {
        range = true,
    })
    vim.api.nvim_create_user_command("PyInteractive", runner.run_interactive, {})
    vim.api.nvim_create_user_command("PyRepeat", runner.repeat_last, {})
    vim.api.nvim_create_user_command("PyHistory", runner.run_from_history, {})
    vim.api.nvim_create_user_command("PyTermToggle", runner.toggle_terminal, {})
    vim.api.nvim_create_user_command("PyTermClose", runner.close_terminal, {})
    vim.api.nvim_create_user_command("PyClearHistory", runner.clear_history, {})

    vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("PythonRunner", { clear = true }),
        pattern = "python",
        callback = function()
            vim.keymap.set(
                "n",
                "<leader>pl",
                runner.run_line,
                { buffer = true, silent = true, desc = "Run Python line" }
            )
            vim.keymap.set(
                "x",
                "<leader>pv",
                runner.run_selection,
                { buffer = true, silent = true, desc = "Run Python selection" }
            )
        end,
    })
end
