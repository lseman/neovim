-- quarto.nvim: first-class support for .qmd files
-- Quarto is the modern successor to RMarkdown and works with Python, R, Julia, etc.
-- It layers on top of otter.nvim for embedded LSP and molten-nvim for execution.
local function goto_quarto_block(lang, reverse)
    require("features.notebooks.cells").jump(lang, reverse)
end

local function with_molten_kernel(run)
    require("features.notebooks.kernel").with_kernel(run)
end

local function cell_picker()
    require("features.notebooks.cells").pick()
end

return {
    "quarto-dev/quarto-nvim",
    ft = { "quarto", "qmd" },
    dependencies = { "jmbuhr/otter.nvim", "nvim-treesitter/nvim-treesitter" },
    init = function()
        local function quarto_target()
            local path = vim.api.nvim_buf_get_name(0)

            if path == "" then
                vim.notify("Save this file before rendering with Quarto.", vim.log.levels.WARN)
                return nil
            end

            local root = vim.fs.root(0, { "_quarto.yml", "_quarto.yaml" })
            return root or path
        end

        local function render(args)
            local target = quarto_target()

            if not target then
                return
            end

            local context = require("features.python.context").resolve(0, "quarto")
            local cmd = { context.executable, "render", target }

            vim.list_extend(cmd, args or {})
            vim.notify("Quarto render started", vim.log.levels.INFO)

            vim.fn.jobstart(cmd, {
                cwd = context.root,
                env = context.env,
                stdout_buffered = true,
                stderr_buffered = true,
                on_exit = function(_, code)
                    local level = code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
                    local message = code == 0 and "Quarto render finished"
                        or ("Quarto render failed with code " .. code)

                    vim.schedule(function()
                        vim.notify(message, level)
                    end)
                end,
            })
        end

        vim.api.nvim_create_user_command("QuartoRender", function()
            render()
        end, {
            desc = "Render the current Quarto file or project",
        })

        vim.api.nvim_create_user_command("QuartoRunCell", function()
            with_molten_kernel(function()
                require("quarto.runner").run_cell()
            end)
        end, {
            desc = "Run the current Quarto code cell",
        })

        vim.api.nvim_create_user_command("QuartoRunAbove", function()
            with_molten_kernel(function()
                require("quarto.runner").run_above()
            end)
        end, {
            desc = "Run all Quarto cells above the cursor",
        })

        vim.api.nvim_create_user_command("QuartoRunLine", function()
            with_molten_kernel(function()
                require("quarto.runner").run_line()
            end)
        end, {
            desc = "Run the current line in the Quarto code cell",
        })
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
            "<leader>qp",
            function()
                require("quarto").quartoPreview()
            end,
            desc = "Quarto: Preview",
        },
        {
            "<leader>qP",
            function()
                vim.cmd "QuartoPreviewNoWatch"
            end,
            desc = "Quarto: Preview no watch",
        },
        {
            "<leader>qq",
            ft = { "quarto", "qmd" },
            function()
                require("quarto").quartoClosePreview()
            end,
            desc = "Quarto: Close preview",
        },
        {
            "<leader>qe",
            "<cmd>QuartoRender<CR>",
            desc = "Quarto: Render",
        },
        {
            "<leader>qE",
            "<cmd>QuartoUpdatePreview<CR>",
            desc = "Quarto: Update preview",
        },
        {
            "<leader>qa",
            function()
                require("quarto").activate()
            end,
            desc = "Quarto: Activate LSP",
        }, -- Run cells via quarto's code runner (delegates to molten)
        {
            "<leader>qr",
            function()
                with_molten_kernel(function()
                    require("quarto.runner").run_cell()
                end)
            end,
            desc = "Quarto: Run cell",
        },
        {
            "<leader>qR",
            function()
                with_molten_kernel(function()
                    require("quarto.runner").run_above()
                end)
            end,
            desc = "Quarto: Run above",
        },
        {
            "<leader>qal",
            function()
                with_molten_kernel(function()
                    require("quarto.runner").run_all()
                end)
            end,
            desc = "Quarto: Run all",
        },
        {
            "<leader>ql",
            function()
                with_molten_kernel(function()
                    require("quarto.runner").run_line()
                end)
            end,
            desc = "Quarto: Run line",
        },
        {
            "<leader>qv",
            function()
                with_molten_kernel(function()
                    require("quarto.runner").run_range()
                end)
            end,
            mode = "v",
            desc = "Quarto: Run selection",
        },
        {
            "<leader>qn",
            function()
                goto_quarto_block("python", false)
            end,
            desc = "Quarto: Next Python code block",
        },
        {
            "<leader>qN",
            function()
                goto_quarto_block("python", true)
            end,
            desc = "Quarto: Previous Python code block",
        },
        {
            "<leader>q]",
            function()
                goto_quarto_block(nil, false)
            end,
            desc = "Quarto: Next code block",
        },
        {
            "<leader>q[",
            function()
                goto_quarto_block(nil, true)
            end,
            desc = "Quarto: Previous code block",
        },
        {
            "<leader>qc",
            cell_picker,
            desc = "Quarto: Cell picker",
        },
        {
            "<F7>",
            function()
                goto_quarto_block(nil, false)
            end,
            desc = "Next cell (F7)",
        },
        {
            "<F8>",
            function()
                goto_quarto_block(nil, true)
            end,
            desc = "Previous cell (F8)",
        },
    },
}
