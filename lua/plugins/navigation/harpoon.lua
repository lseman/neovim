return {
    "ThePrimeagen/harpoon",
    branch = "harpoon2",
    dependencies = {
        "nvim-lua/plenary.nvim",
    },

    event = "User FilePost",

    config = function()
        local harpoon = require "harpoon"
        local map = vim.keymap.set
        local opts = { noremap = true, silent = true }

        local active_root
        local function absolute(path)
            if path:sub(1, 1) == "/" then
                return path
            end
            return vim.fs.joinpath(active_root or require("editor.root").get(), path)
        end
        -- Absolute items remain valid when cwd changes within the same project.
        -- Keep a single Harpoon list per resolved project.
        harpoon:setup({
            default = {
                create_list_item = function(_, name)
                    return {
                        value = absolute(name or vim.api.nvim_buf_get_name(0)),
                        context = {
                            row = vim.api.nvim_win_get_cursor(0)[1],
                            col = vim.api.nvim_win_get_cursor(0)[2],
                        },
                    }
                end,
                BufLeave = function(args, list)
                    local item = list:get_by_value(vim.api.nvim_buf_get_name(args.buf))
                    if item then
                        local cursor = vim.api.nvim_win_get_cursor(0)
                        item.context = { row = cursor[1], col = cursor[2] }
                    end
                end,
            },
            settings = {
                save_on_toggle = true,
                sync_on_ui_close = true,
                key = function()
                    return require("editor.root").get()
                end,
            },
        })

        local function current_list()
            active_root = require("editor.root").get()
            local list = harpoon:list()
            for _, item in pairs(list.items) do
                item.value = absolute(item.value)
            end
            return list
        end

        -- ── Your preferred shortcuts ────────────────────────────────────────────
        local function add_current_file()
            local list = current_list()
            list:add()
            vim.notify(("Added file to Harpoon (%d items)"):format(list:length()), vim.log.levels.INFO)
        end

        local function remove_current_file()
            current_list():remove()
            vim.notify("Removed current file from Harpoon", vim.log.levels.INFO)
        end

        local function compact_list(list)
            local items = {}

            for i = 1, list:length() do
                if list.items[i] then
                    table.insert(items, list.items[i])
                end
            end

            list.items = items
            list._length = #items
        end

        local function open_list()
            local list = current_list()
            compact_list(list)
            harpoon.ui:toggle_quick_menu(list)
            if harpoon.ui.bufnr and vim.api.nvim_buf_is_valid(harpoon.ui.bufnr) then
                vim.b[harpoon.ui.bufnr].project_root = active_root
            end
        end

        map("n", "<F2>", add_current_file, vim.tbl_extend("force", opts, { desc = "Harpoon: Add file" }))
        map("n", "<F3>", remove_current_file, vim.tbl_extend("force", opts, { desc = "Harpoon: Remove current" }))
        map("n", "<F4>", open_list, vim.tbl_extend("force", opts, { desc = "Harpoon: List" }))
        map("n", "<leader>ha", add_current_file, vim.tbl_extend("force", opts, { desc = "Harpoon: Add file" }))

        -- ── Additional useful mappings (grouped under <leader>h) ────────────────
        map("n", "<leader>hm", open_list, vim.tbl_extend("force", opts, { desc = "Harpoon: List" }))

        -- Cycle through marks
        map("n", "<C-S-P>", function()
            current_list():prev({ ui_nav_wrap = true })
        end, vim.tbl_extend("force", opts, { desc = "Harpoon: Previous" }))
        map("n", "<C-S-N>", function()
            current_list():next({ ui_nav_wrap = true })
        end, vim.tbl_extend("force", opts, { desc = "Harpoon: Next" }))

        -- Remove / Clear
        map("n", "<leader>hd", remove_current_file, vim.tbl_extend("force", opts, { desc = "Harpoon: Remove current" }))

        map("n", "<leader>hc", function()
            current_list():clear()
            vim.notify("Harpoon list cleared", vim.log.levels.WARN)
        end, vim.tbl_extend("force", opts, { desc = "Harpoon: Clear all" }))
    end,
}
