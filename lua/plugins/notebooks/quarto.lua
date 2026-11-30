-- quarto.nvim: first-class support for .qmd files
-- Quarto is the modern successor to RMarkdown and works with Python, R, Julia, etc.
-- It layers on top of otter.nvim for embedded LSP and molten-nvim for execution.
return {
    "quarto-dev/quarto-nvim",
    ft = { "quarto", "qmd" },
    dependencies = { "jmbuhr/otter.nvim", "nvim-treesitter/nvim-treesitter" },
    init = function()
        require("features.notebooks.quarto").setup()
    end,
    opts = {
        debug = false,
        closePreviewOnExit = true,
        lspFeatures = {
            enabled = true,
            chunks = "curly", -- "curly" = {python} blocks, "all" = any fenced block
            languages = { "python", "r", "julia", "bash", "lua" },
            diagnostics = {
                enabled = true,
                triggers = { { event = "BufWritePost" } },
            },
            completion = {
                enabled = true, -- uses blink.cmp
            },
        },
        codeRunner = {
            enabled = true,
            default_method = "molten", -- use molten for interactive execution
            never_run = { "yaml" },
        },
    },
    config = function(_, opts)
        local quarto = require "quarto"
        quarto.setup(opts)
        quarto.quartoPreview = require("features.notebooks.preview").open
        vim.api.nvim_create_user_command("QuartoPreview", quarto.quartoPreview, { nargs = "*" })
    end,
    keys = {
        {
            "<leader>Qp",
            function()
                require("quarto").quartoPreview()
            end,
            desc = "Quarto: Preview",
        },
        {
            "<leader>QP",
            function()
                vim.cmd "QuartoPreviewNoWatch"
            end,
            desc = "Quarto: Preview no watch",
        },
        {
            "<leader>Qq",
            ft = { "quarto", "qmd" },
            function()
                require("quarto").quartoClosePreview()
            end,
            desc = "Quarto: Close preview",
        },
        {
            "<leader>Qe",
            "<cmd>QuartoRender<CR>",
            desc = "Quarto: Render",
        },
        {
            "<leader>QE",
            "<cmd>QuartoUpdatePreview<CR>",
            desc = "Quarto: Update preview",
        },
        {
            "<leader>Qa",
            function()
                require("quarto").activate()
            end,
            desc = "Quarto: Activate LSP",
        }, -- Run cells via quarto's code runner (delegates to molten)
        {
            "<leader>Qr",
            function()
                require("features.notebooks.quarto").run "run_cell"
            end,
            desc = "Quarto: Run cell",
        },
        {
            "<leader>QR",
            function()
                require("features.notebooks.quarto").run "run_above"
            end,
            desc = "Quarto: Run above",
        },
        {
            "<leader>Qal",
            function()
                require("features.notebooks.quarto").run "run_all"
            end,
            desc = "Quarto: Run all",
        },
        {
            "<leader>Ql",
            function()
                require("features.notebooks.quarto").run "run_line"
            end,
            desc = "Quarto: Run line",
        },
        {
            "<leader>Qv",
            function()
                require("features.notebooks.quarto").run "run_range"
            end,
            mode = "v",
            desc = "Quarto: Run selection",
        },
        {
            "<leader>Qn",
            function()
                require("features.notebooks.cells").jump("python", false)
            end,
            desc = "Quarto: Next Python code block",
        },
        {
            "<leader>QN",
            function()
                require("features.notebooks.cells").jump("python", true)
            end,
            desc = "Quarto: Previous Python code block",
        },
        {
            "<leader>Q]",
            function()
                require("features.notebooks.cells").jump(nil, false)
            end,
            desc = "Quarto: Next code block",
        },
        {
            "<leader>Q[",
            function()
                require("features.notebooks.cells").jump(nil, true)
            end,
            desc = "Quarto: Previous code block",
        },
        {
            "<leader>Qc",
            function()
                require("features.notebooks.cells").pick()
            end,
            desc = "Quarto: Cell picker",
        },
        {
            "<F7>",
            function()
                require("features.notebooks.cells").jump(nil, false)
            end,
            desc = "Next cell (F7)",
        },
        {
            "<F8>",
            function()
                require("features.notebooks.cells").jump(nil, true)
            end,
            desc = "Previous cell (F8)",
        },
    },
}
