local M = {}

function M.setup(map)
    local actions = require "editor.actions"
    local default_opts = { noremap = true, silent = true }

    for _, key in ipairs({ "j", "k", "<Down>", "<Up>" }) do
        local motion = (key == "j" or key == "<Down>") and "j" or "k"
        map({ "n", "x" }, key, "v:count == 0 ? 'g" .. motion .. "' : '" .. motion .. "'", {
            expr = true,
            silent = true,
            desc = motion == "j" and "Down" or "Up",
        })
    end
    for _, key in ipairs({ "]e", "[e" }) do
        map("n", key, function()
            vim.diagnostic.jump({
                count = (key == "]e" and 1 or -1) * vim.v.count1,
                severity = vim.diagnostic.severity.ERROR,
                on_jump = function(_, buf)
                    vim.diagnostic.open_float({ bufnr = buf, scope = "cursor", focus = false })
                end,
            })
        end, { desc = key == "]e" and "Next error" or "Previous error" })
    end

    -- ── Core ─────────────────────────────────────────────────────────────

    -- Save
    map(
        { "n", "v", "i" },
        "<C-s>",
        "<cmd>update<CR>",
        vim.tbl_extend("force", default_opts, {
            desc = "Save file",
        })
    )

    -- Quit with confirmation
    map(
        { "n", "v", "i" },
        "<C-q>",
        actions.quit,
        vim.tbl_extend("force", default_opts, {
            desc = "Quit (confirm if modified)",
        })
    )

    -- Undo / Redo
    map("n", "<C-z>", "u", { silent = true, desc = "Undo" })
    map("n", "<C-S-z>", "<C-r>", { silent = true, desc = "Redo" })
    map("i", "<C-z>", "<C-o>u", { silent = true, desc = "Undo" })
    map("i", "<C-S-z>", "<C-o><C-r>", { silent = true, desc = "Redo" })

    -- ── Smart arrows in insert mode ───────────────────────

    map("i", "<Left>", actions.smart_left, {
        expr = true,
        noremap = true,
        desc = "Smart left – jump to previous line if at start",
    })
    map("i", "<Right>", actions.smart_right, {
        expr = true,
        noremap = true,
        desc = "Smart right – jump to next line if at end",
    })

    -- ── Text & Clipboard ────────────────────────────────────────────────

    map("v", "<C-c>", '"+y', { silent = true, desc = "Copy selection" })
    map("n", "<C-v>", '"+p', { silent = true, desc = "Paste after cursor" })
    map("n", "<C-S-v>", '"+P', { silent = true, desc = "Paste before cursor" })
    map("i", "<C-v>", "<C-r>+", { silent = true, desc = "Paste" })
    map("v", "<C-v>", '"_dP', { silent = true, desc = "Paste over selection" })

    map(
        { "n", "v", "i" },
        "<C-a>",
        "<Esc>ggVG",
        vim.tbl_extend("force", default_opts, {
            desc = "Select all",
        })
    )

    map("v", "<Tab>", ">gv", { silent = true, desc = "Indent selection" })
    map("v", "<S-Tab>", "<gv", { silent = true, desc = "Unindent selection" })

    -- ── Plugins & Utilities ─────────────────────────────────────────────

    map(
        "n",
        "<C-b>",
        actions.math_popup,
        vim.tbl_extend("force", default_opts, {
            desc = "Nabla popup",
        })
    )

    map(
        "n",
        "<F9>",
        actions.line_code_action,
        vim.tbl_extend("force", default_opts, {
            desc = "Show code actions",
        })
    )

    -- ── Cheatsheet ──────────────────────────────────────────────────────────────
    map(
        "n",
        "<leader>?s",
        function()
            require("features.cheatsheet").open()
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Open keymap cheatsheet",
        })
    )

    -- ── Commenting ────────────────────────────────────────────────────────────
    map("n", "<leader>/", "gcc", { remap = true, desc = "Toggle line comment" })
    map("x", "<leader>/", "gc", { remap = true, desc = "Toggle selection comment" })

    -- Global editor actions are registered here; Which-key reads their descriptions.
    map("n", "<leader>ww", "<cmd>update<CR>", { desc = "Save" })
    map("n", "<leader>wW", "<cmd>wa<CR>", { desc = "Save All" })
    map("n", "<leader>qq", "<cmd>confirm q<CR>", { desc = "Quit" })
    map("n", "<leader>qQ", "<cmd>confirm qa<CR>", { desc = "Quit All" })
    map("n", "<leader>u/", "<cmd>nohlsearch<CR>", { desc = "Clear Search Highlight" })
end

return M
