local M = {}

function M.setup(map)
    local actions = require "editor.actions"
    local buffers = require "editor.tab_buffers"
    local default_opts = { noremap = true, silent = true }

    -- ── Navigation ───────────────────────────────────────────────────────

    -- Window navigation with <C-w>h/j/k/l
    map("n", "<C-w>h", "<C-w>h", default_opts)
    map("n", "<C-w>j", "<C-w>j", default_opts)
    map("n", "<C-w>k", "<C-w>k", default_opts)
    map("n", "<C-w>l", "<C-w>l", default_opts)

    -- Resize windows with <C-Up/Down/Left/Right>
    map("n", "<C-Up>", "<cmd>resize +2<CR>", default_opts)
    map("n", "<C-Down>", "<cmd>resize -2<CR>", default_opts)
    map("n", "<C-Left>", "<cmd>vertical resize -2<CR>", default_opts)
    map("n", "<C-Right>", "<cmd>vertical resize +2<CR>", default_opts)

    map(
        { "n", "i", "t" },
        "<C-t>",
        actions.toggle_terminal,
        vim.tbl_extend("force", default_opts, {
            desc = "Toggle terminal",
        })
    )

    -- ── Search / Picker (Snacks) ────────────────────────────────────────────

    map(
        "n",
        ";",
        function()
            Snacks.picker.smart({ cwd = require("editor.root").get() })
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Smart find",
        })
    )

    map(
        "n",
        ".",
        function()
            Snacks.picker.grep({ cwd = require("editor.root").get() })
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Live grep",
        })
    )

    map(
        "n",
        ",",
        function()
            Snacks.picker.buffers(buffers.picker_options())
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Buffers",
        })
    )

    map(
        { "n", "v", "i" },
        "<C-S-f>",
        actions.find_in_files,
        vim.tbl_extend("force", default_opts, {
            desc = "Find in files",
        })
    )

    map(
        "n",
        "<C-e>",
        function()
            actions.toggle_explorer()
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Toggle Explorer",
        })
    )

    map(
        "n",
        "<C-f>",
        function()
            Snacks.picker.lines()
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Fuzzy find in current buffer",
        })
    )

    map(
        "n",
        "<leader>qg",
        function()
            Snacks.picker.grep({
                cwd = require("editor.root").get(),
                hidden = true,
                ignored = false,
                exclude = { ".git" },
                title = "Grep -> quickfix with <C-q>",
            })
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Grep to quickfix",
        })
    )

    map(
        "n",
        "<leader>qd",
        function()
            vim.diagnostic.setqflist({
                open = true,
                title = "Diagnostics",
            })
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Diagnostics to quickfix",
        })
    )

    -- ── Quickfix / Location List Navigation ─────────────────────────────────

    -- Quickfix navigation
    map("n", "]q", function()
        vim.cmd.cnext({ count = vim.v.count1 })
    end, { desc = "Next quickfix" })
    map("n", "[q", function()
        vim.cmd.cprev({ count = vim.v.count1 })
    end, { desc = "Previous quickfix" })

    -- Location list navigation
    map("n", "]l", function()
        vim.cmd.lnext({ count = vim.v.count1 })
    end, { desc = "Next location" })
    map("n", "[l", function()
        vim.cmd.lprev({ count = vim.v.count1 })
    end, { desc = "Previous location" })

    -- ── Diagnostics ───────────────────────────────────────────────────────

    map("n", "<leader>cd", function()
        Snacks.picker.diagnostics()
    end, { desc = "Diagnostics (buffer)" })

    map("n", "<leader>cn", function()
        vim.diagnostic.jump({ count = 1 })
    end, { desc = "Next diagnostic" })

    map("n", "<leader>cp", function()
        vim.diagnostic.jump({ count = -1 })
    end, { desc = "Previous diagnostic" })
end

return M
