return {
    "nvim-neotest/neotest",
    event = "User FilePost",

    dependencies = {
        "nvim-neotest/neotest-python",
        "nvim-lua/plenary.nvim",
        "nvim-treesitter/nvim-treesitter",
        "nvim-neotest/nvim-nio",
    },

    opts = function()
        return {
            adapters = {
                require "neotest-python"({
                    python = function(root)
                        return require("features.python.context").resolve(vim.fs.joinpath(root, "__neotest__.py")).executable
                    end,
                }),
            },
            status = { virtual_text = true },
        }
    end,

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
                require("neotest").run.run_last()
            end,
            desc = "Neotest: Run last test",
        },
        {
            "<leader>tv",
            function()
                require("neotest").output.open({
                    enter = true,
                    height = 12,
                })
            end,
            desc = "Neotest: Open test output",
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
                require("neotest").run.run({ strategy = "dap" })
            end,
            desc = "Neotest: Debug test",
        },
    },
}
