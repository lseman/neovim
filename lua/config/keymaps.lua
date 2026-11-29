local M = {}

function M.setup()
    -- lua/config/keymaps.lua
    -- Simplified – no custom nmap/imap/vmap helpers
    -- Track this module's mappings so reload can remove obsolete bindings.
    local map = require("editor.mappings").reset "config.keymaps"
    local buffers = require "editor.tab_buffers"
    local default_opts = {
        noremap = true,
        silent = true,
    }

    local function toggle_explorer()
        local open = Snacks.picker.get({
            source = "explorer",
        })
        if #open > 0 then
            for _, picker in ipairs(open) do
                picker:close()
            end
            return
        end
        Snacks.explorer({ cwd = require("editor.root").get() })
    end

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
                float = true,
            })
        end, { desc = key == "]e" and "Next error" or "Previous error" })
    end

    -- ── 1. Core ─────────────────────────────────────────────────────────────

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
    local function smart_quit()
        if vim.bo.modified then
            local choice = vim.fn.confirm("Save changes before quitting?", "&Yes\n&No\n&Cancel", 1)
            if choice == 1 then
                vim.cmd "silent! wqa"
            elseif choice == 2 then
                vim.cmd "silent! qa!"
            end
        else
            vim.cmd "silent! qa"
        end
    end

    map(
        { "n", "v", "i" },
        "<C-q>",
        function()
            local mode = vim.api.nvim_get_mode().mode
            if mode:find "i" then
                vim.cmd "stopinsert"
            end
            if mode:find "[vV]" then
                vim.cmd.normal({ args = { vim.keycode "<Esc>" }, bang = true })
            end
            vim.schedule(smart_quit)
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Quit (confirm if modified)",
        })
    )

    -- Undo / Redo
    map("n", "<C-z>", "u", default_opts)
    map("n", "<C-S-z>", "<C-r>", default_opts)
    map("i", "<C-z>", "<C-o>u", default_opts)
    map("i", "<C-S-z>", "<C-o><C-r>", default_opts)

    -- ── 2. Navigation ───────────────────────────────────────────────────────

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
        function()
            local project_cwd = require("editor.root").get()
            if vim.api.nvim_get_mode().mode:find "i" then
                vim.cmd "stopinsert"
            end

            vim.schedule(function()
                Snacks.terminal.toggle(nil, {
                    cwd = project_cwd,
                    win = {
                        position = "bottom",
                        height = 0.32,
                    },
                    interactive = true,
                })
            end)
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Toggle terminal",
        })
    )

    -- ── Smart arrows in insert mode (still included) ───────────────────────

    local function smart_left()
        local col = vim.api.nvim_win_get_cursor(0)[2]
        if col == 0 then
            local row = vim.api.nvim_win_get_cursor(0)[1]
            if row > 1 then
                return "<Up><End>"
            end
            return ""
        end
        return "<Left>"
    end

    local function smart_right()
        local cursor = vim.api.nvim_win_get_cursor(0)
        local line = vim.api.nvim_get_current_line()
        if cursor[2] >= #line then
            local line_count = vim.api.nvim_buf_line_count(0)
            if cursor[1] < line_count then
                return "<Down><Home>"
            end
            return ""
        end
        return "<Right>"
    end

    map("i", "<Left>", smart_left, {
        expr = true,
        noremap = true,
        desc = "Smart left – jump to previous line if at start",
    })
    map("i", "<Right>", smart_right, {
        expr = true,
        noremap = true,
        desc = "Smart right – jump to next line if at end",
    })

    -- ── 3. Buffers & Tabs ──────────────────────────────────────────────────

    map("n", "<C-]>", function()
        buffers.cycle(1)
    end, default_opts)
    map("n", "<A-[>", function()
        buffers.cycle(-1)
    end, default_opts)

    -- Buffer 1–9
    for i = 1, 9 do
        map("n", "<C-" .. i .. ">", function()
            buffers.go(i)
        end, {
            noremap = true,
            silent = true,
            desc = "Buffer " .. i,
        })
    end

    map("n", "<leader>tn", "<cmd>tabnew<CR>", default_opts)
    map("n", "<leader>tc", "<cmd>tabclose<CR>", default_opts)
    map("n", "<leader>to", "<cmd>tabonly<CR>", default_opts)

    -- ── 4. Text & Clipboard ────────────────────────────────────────────────

    map("v", "<C-c>", '"+y', default_opts)
    map("n", "<C-v>", '"+p', default_opts)
    map("n", "<C-S-v>", '"+P', default_opts)
    map("i", "<C-v>", "<C-r>+", default_opts)
    map("v", "<C-v>", '"_dP', default_opts)

    map(
        { "n", "v", "i" },
        "<C-a>",
        "<Esc>ggVG",
        vim.tbl_extend("force", default_opts, {
            desc = "Select all",
        })
    )

    map("v", "<Tab>", ">gv", default_opts)
    map("v", "<S-Tab>", "<gv", default_opts)

    -- ── 6. Search / Picker (Snacks) ────────────────────────────────────────────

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
        function()
            local project_cwd = require("editor.root").get()
            local mode = vim.api.nvim_get_mode().mode
            if mode:find "i" then
                vim.cmd "stopinsert"
            elseif mode:find "[vV]" then
                vim.cmd.normal({ args = { vim.keycode "<Esc>" }, bang = true })
            end

            vim.schedule(function()
                Snacks.picker.grep({
                    cwd = project_cwd,
                    hidden = true,
                    ignored = false,
                    exclude = { ".git" },
                })
            end)
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Find in files",
        })
    )

    map(
        "n",
        "<C-e>",
        function()
            toggle_explorer()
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

    -- ── 8. Plugins & Utilities ─────────────────────────────────────────────

    map(
        "n",
        "<C-b>",
        function()
            local ok, nabla = pcall(require, "nabla")
            if not ok then
                vim.notify("nabla is not available", vim.log.levels.WARN)
                return
            end

            nabla.popup({
                border = require("config.ui").border,
            })
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Nabla popup",
        })
    )

    map(
        "n",
        "<F9>",
        function()
            local bufnr = 0
            local line = vim.api.nvim_win_get_cursor(0)[1] - 1
            local diagnostics = vim.diagnostic.get(bufnr, {
                lnum = line,
            })
            vim.lsp.buf.code_action({
                context = {
                    diagnostics = diagnostics,
                },
            })
        end,
        vim.tbl_extend("force", default_opts, {
            desc = "Show code actions",
        })
    )

    -- ── 9. Quickfix / Location List Navigation ─────────────────────────────────

    -- Quickfix navigation
    map("n", "]q", function()
        vim.fn.cnext()
    end, { desc = "Next quickfix" })
    map("n", "[q", function()
        vim.fn.cprev()
    end, { desc = "Previous quickfix" })

    -- Location list navigation
    map("n", "]l", function()
        vim.fn.lnext()
    end, { desc = "Next location" })
    map("n", "[l", function()
        vim.fn.lprev()
    end, { desc = "Previous location" })

    -- ── 10. Buffer Navigation ────────────────────────────────────────────────

    map("n", "<Tab>", function()
        buffers.cycle(1)
    end, { desc = "Next buffer" })
    map("n", "<S-Tab>", function()
        buffers.cycle(-1)
    end, { desc = "Previous buffer" })
    map("n", "<leader>bd", function()
        buffers.close()
    end, { desc = "Close buffer" })
    map("n", "<leader>bD", buffers.close_others, { desc = "Close other buffers in tab" })

    map("n", "]d", function()
        vim.diagnostic.jump({ count = vim.v.count1, float = true })
    end, { desc = "Next diagnostic" })
    map("n", "[d", function()
        vim.diagnostic.jump({ count = -vim.v.count1, float = true })
    end, { desc = "Previous diagnostic" })
    map("n", "<leader>dl", vim.diagnostic.open_float, { desc = "Line diagnostics" })

    -- ── 11. Diagnostics ───────────────────────────────────────────────────────

    map("n", "<leader>cd", function()
        Snacks.picker.diagnostics()
    end, { desc = "Diagnostics (buffer)" })

    map("n", "<leader>cn", function()
        vim.diagnostic.jump({ count = 1 })
    end, { desc = "Next diagnostic" })

    map("n", "<leader>cp", function()
        vim.diagnostic.jump({ count = -1 })
    end, { desc = "Previous diagnostic" })

    -- ── Cheatsheet ──────────────────────────────────────────────────────────────
    map(
        "n",
        "<leader>fc",
        function()
            require("config.cheatsheet").open()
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
