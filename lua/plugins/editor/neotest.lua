return {
    "nvim-neotest/neotest",
    event = "User FilePost",

    dependencies = {
        "nvim-neotest/neotest-python",
        "folke/snacks.nvim", -- snacks adapter
        "nvim-neotest/nvim-nio",
    },

    opts = {
        -- Use snacks.nvim adapter for picker/terminal integration
        adapter = "snacks",

        -- Python: pytest
        -- Respects .venv / venv / pyproject.toml / setup.cfg discovery
        adapters = {
            ["neotest-python"] = {},
        },

        -- Highlight failed tests with diagnostic signs
        -- Already works via vim.diagnostic — no extra config needed
        status = {
            virtual_text = true,
            virtual_lines = false,
        },
    },

    keys = {
        {
            "<leader>tt",
            function()
                require("neotest").run.run()
            end,
            desc = "Neotest: Run test",
        },
        {
            "<leader>tT",
            function()
                require("neotest").run.run(vim.fn.expand "%")
            end,
            desc = "Neotest: Run all tests in file",
        },
        {
            "<leader>tr",
            function()
                require("neotest").run.run {
                    strategy = {
                        id = "floating",
                        height = 12,
                        width = 80,
                    },
                }
            end,
            desc = "Neotest: Run last test",
        },
        {
            "<leader>tv",
            function()
                require("neotest").output.open {
                    enter = true,
                    height = 12,
                }
            end,
            desc = "Neotest: Toggle output panel",
        },
        {
            "<leader>tn",
            function()
                require("neotest").jump.next()
            end,
            desc = "Neotest: Next test",
        },
        {
            "<leader>tp",
            function()
                require("neotest").jump.prev()
            end,
            desc = "Neotest: Previous test",
        },
        {
            "<leader>tw",
            function()
                require("neotest").watch.toggle(vim.fn.expand "%")
            end,
            desc = "Neotest: Toggle watch mode",
        },
        {
            "<leader>td",
            function()
                require("neotest").run.run {
                    strategy = {
                        id = "dap",
                    },
                }
            end,
            desc = "Neotest: Debug test",
        },
    },
}
