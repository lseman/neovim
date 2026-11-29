return { -- 1) Molten
    {
        "benlubas/molten-nvim",
        dependencies = { "folke/snacks.nvim" },
        -- Remote plugins auto-register in Neovim 0.10+ (no UpdateRemotePlugins needed).
        -- Do NOT use `cmd` here — it creates lazy stubs that shadow the real
        -- remote-plugin commands.  Load eagerly on notebook/python filetypes.
        lazy = false,
        init = function()
            -- Output window behaviour
            vim.g.molten_auto_open_output = true
            vim.g.molten_auto_close_output = false
            vim.g.molten_enter_output_behavior = "open_then_enter"
            vim.g.molten_auto_init_behavior = "raise"

            -- Output window appearance
            vim.g.molten_output_win_max_height = 20
            vim.g.molten_output_win_max_width = 100
            vim.g.molten_output_win_border = require("config.ui").border_chars()
            vim.g.molten_output_win_style = "minimal" -- cleaner float (no statusline, etc.)
            vim.g.molten_output_win_cover_gutter = false
            vim.g.molten_use_border_highlights = true -- use highlight groups for border colours

            -- Virtual-text inline summary
            vim.g.molten_virt_text_output = true
            vim.g.molten_virt_lines_off_screen = true -- keep virt lines even when cell is off-screen
            vim.g.molten_virt_text_max_lines = 20 -- more lines visible in the inline summary
            vim.g.molten_output_virt_lines = true
            vim.g.molten_output_show_more = true -- show "N more lines" indicator when truncated
            vim.g.molten_wrap_output = true

            -- Images
            vim.g.molten_image_provider = "snacks.nvim"
            vim.g.molten_auto_image_popup = true
            vim.g.molten_image_location = "both" -- show inline AND in popup
            vim.g.molten_save_path = vim.fn.stdpath "data" .. "/molten"

            -- Performance
            vim.g.molten_tick_rate = 150
            vim.g.molten_copy_output = false
        end,
        config = function()
            local kernel = require "features.notebooks.kernel"
            local prompt = require "prompt"
            prompt.prompt_init = kernel.prompt_init
            prompt.prompt_init_and_run = kernel.prompt_init_and_run

            vim.g._prompt_init = prompt.prompt_init
            vim.g._prompt_init_and_run = prompt.prompt_init_and_run

            require("features.notebooks.state").setup()
            vim.api.nvim_create_user_command("NotebookMode", function()
                require("features.notebooks.execution").prepare()
            end, { desc = "Prepare current buffer for notebook work" })
        end,
        keys = {
            {
                "<leader>mi",
                "<cmd>MoltenInit<CR>",
                desc = "Molten Init (select kernel)",
            },
            {
                "<leader>ml",
                function()
                    require("features.notebooks.execution").line()
                end,
                desc = "Evaluate current line",
            },
            {
                "<leader>mo",
                "<cmd>MoltenShowOutput<CR>",
                desc = "Show/enter output window",
            },
            {
                "<leader>mh",
                "<cmd>MoltenHideOutput<CR>",
                desc = "Hide output window",
            },
            {
                "<leader>md",
                "<cmd>MoltenDelete<CR>",
                desc = "Delete current cell output",
            },
            {
                "<leader>mr",
                "<cmd>MoltenReevaluateCell<CR>",
                desc = "Re-evaluate cell",
            },
            {
                "<leader>mc",
                function()
                    require("features.notebooks.execution").visual()
                end,
                mode = "v",
                desc = "Evaluate visual selection",
            },
            {
                "<leader>ms",
                "<cmd>MoltenStateSave<CR>",
                desc = "Save Molten state",
            },
            {
                "<leader>mL",
                "<cmd>MoltenStateLoad<CR>",
                desc = "Load Molten state",
            },
            {
                "<leader>mn",
                "<cmd>NotebookMode<CR>",
                desc = "Notebook mode",
            },
            {
                "<leader>mR",
                "<cmd>MoltenRestart!<CR>",
                desc = "Restart kernel (clear outputs)",
            },
            {
                "<leader>mA",
                function()
                    require("features.notebooks.execution").restart_all()
                end,
                desc = "Restart kernel & run all cells",
            },
            {
                "<leader>mI",
                "<cmd>MoltenInterrupt<CR>",
                desc = "Interrupt kernel",
            },
            {
                "<leader>mm",
                function()
                    require("features.notebooks.execution").cell()
                end,
                desc = "Run current %% cell",
            },
            {
                "<F5>",
                function()
                    require("features.notebooks.execution").cell()
                end,
                desc = "Run current cell (F5)",
            },
            {
                "<F6>",
                function()
                    require("features.notebooks.execution").all()
                end,
                desc = "Run all cells (F6)",
            },
        },
    },
}
