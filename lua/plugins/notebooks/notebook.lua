local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h:h")

return {
    name = "notebook.nvim",
    dir = root .. "/local/notebook.nvim",
    lazy = false, -- Own *.ipynb reads before the first notebook opens.
    dependencies = { "folke/snacks.nvim" },
    keys = {
        { "<F5>", "<cmd>NotebookRun<CR>", desc = "Run current cell (F5)" },
        { "<F6>", "<cmd>NotebookRunAll<CR>", desc = "Run all cells (F6)" },
        { "<F7>", "<cmd>NotebookNext<CR>", desc = "Next cell (F7)" },
        { "<F8>", "<cmd>NotebookPrevious<CR>", desc = "Previous cell (F8)" },
    },
    opts = {
        auto_open = true,
        python = require("config.notebook").python,
        prepare_start = require("config.notebook").ensure,
        on_refresh = require("features.notebook.lsp").refresh,
    },
    config = function(_, opts)
        require("notebook").setup(opts)
        require("features.notebook.lsp").setup()
    end,
}
