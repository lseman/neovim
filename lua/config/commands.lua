local M = {}

function M.setup()
    local map = require("editor.mappings").reset "config.commands"
    vim.api.nvim_create_user_command("NotebookSetup", function()
        require("config.notebook").install()
    end, { desc = "Set up the Jupyter notebook runtime" })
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

    vim.api.nvim_create_user_command("Reload", function()
        package.loaded["config.reload"] = nil
        require("config.reload").reload()
    end, {
        desc = "Reload editor configuration",
    })
    vim.api.nvim_create_user_command("Rconf", function()
        vim.cmd.Reload()
    end, {
        desc = "Alias for Reload",
    })
    -- Lowercase user commands are reserved by Neovim. Expand only the exact
    -- command, so searches, substitutions, and command arguments stay literal.
    vim.cmd [[cnoreabbrev <expr> reload getcmdtype() == ':' && getcmdline() ==# 'reload' && getcmdpos() == 7 ? 'Reload' : 'reload']]

    map("n", "<leader>?H", "<cmd>ConfigHealth<CR>", {
        desc = "Config health",
    })
end

return M
