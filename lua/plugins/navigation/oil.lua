local function jump_to_file(bufnr)
    local oil = require "oil"
    local dir = oil.get_current_dir(bufnr)
    if not dir then
        return
    end
    local dir_norm = vim.fs.normalize(dir):gsub("/+$", "")

    Snacks.picker.files({
        cwd = dir,
        title = "Jump to file",
        actions = {
            default = function(entries)
                local entry = entries[1]
                if not entry then
                    return
                end
                local file_path = entry.value
                if not file_path then
                    return
                end
                local target_dir = vim.fn.fnamemodify(file_path, ":h")
                local target_name = vim.fn.fnamemodify(file_path, ":t")

                if target_dir ~= dir_norm then
                    oil.open(target_dir)
                else
                    for lnum = 1, vim.api.nvim_buf_line_count(bufnr) do
                        local e = oil.get_entry_on_line(bufnr, lnum)
                        if e and e.name == target_name then
                            vim.api.nvim_win_set_cursor(0, { lnum, 0 })
                            break
                        end
                    end
                end
            end,
        },
    })
end

return {
    {
        "stevearc/oil.nvim",
        event = "VeryLazy",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        keys = {
            {
                "<leader>-",
                function()
                    require("oil").open()
                end,
                desc = "Open oil file explorer",
            },
            {
                "<leader>cw",
                function()
                    require("oil").open(vim.fn.getcwd())
                end,
                desc = "Open oil in nvim's working directory",
            },
            {
                "<c-up>",
                function()
                    require("oil").open(vim.fn.getcwd())
                end,
                desc = "Open oil in cwd",
            },
            {
                "\\",
                function()
                    require("oil").open()
                end,
                desc = "Open oil",
            },
        },
        opts = {
            lsp_file_methods = { enabled = true, timeout_ms = 1000, autosave_changes = false },
            delete_to_trash = true,
            buf_options = {
                buftype = "nofile",
                filetype = "oil",
            },
            view_options = {
                show_hidden = true,
                is_hidden_file = function(name, _)
                    return vim.startswith(name, ".")
                end,
                highlight_filename = function()
                    return nil
                end,
                natural_order = true,
                sort = { { "type", "asc" }, { "name", "asc" } },
            },
            columns = { "icon" },
            float = {
                padding = require("config.ui").spacing.oil,
                border = require("config.ui").border,
                max_height = 0.9,
                min_height = 6,
                width = 0.6,
                win_options = {
                    winblend = 0,
                },
            },
            win_options = {
                winhighlight = "Normal:Normal,FloatBorder:FloatBorder,CursorLine:Visual,CursorLineNr:Visual",

                number = true,
                relativenumber = true,

                signcolumn = "yes",
                statuscolumn = "%=%{v:relnum == 0 ? v:lnum : v:relnum} %s ",

                foldenable = false,
                cursorcolumn = false,
                foldcolumn = "0",
                spell = false,
                list = false,
            },
            preview_win = {
                update_on_cursor_moved = true,
                preview_method = "fast_scratch",
            },
            keymaps = {
                ["<C-h>"] = false,
                ["<C-l>"] = false,
                ["<CR>"] = "actions.select",
                ["<C-s>"] = {
                    "actions.select",
                    opts = {
                        horizontal = true,
                    },
                    desc = "Open split",
                },
                ["<C-v>"] = {
                    "actions.select",
                    opts = {
                        vertical = true,
                    },
                    desc = "Open vsplit",
                },
                ["<C-t>"] = {
                    "actions.select",
                    opts = {
                        tab = true,
                    },
                    desc = "Open in new tab",
                },
                ["<C-c>"] = "actions.close",
                ["q"] = "actions.close",
                ["<C-u>"] = {
                    "actions.preview",
                    desc = "Preview",
                },
                ["<C-k>"] = {
                    "actions.preview_scroll_up",
                    mode = "n",
                    desc = "Scroll preview up",
                },
                ["<C-j>"] = {
                    "actions.preview_scroll_down",
                    mode = "n",
                    desc = "Scroll preview down",
                },
                ["-"] = "actions.parent",
                ["_"] = "actions.open_cwd",
                ["g."] = "actions.toggle_hidden",
                ["g\\"] = "actions.toggle_trash",
                ["<tab>"] = {
                    "actions.select",
                    opts = {
                        tab = true,
                    },
                    desc = "Open in new tab",
                },
                ["p"] = {
                    "actions.preview",
                    desc = "Preview",
                },
                ["g?"] = {
                    "actions.show_help",
                    mode = "n",
                    desc = "Show Oil keymaps",
                },
                ["<C-f>"] = {
                    function()
                        jump_to_file(vim.api.nvim_get_current_buf())
                    end,
                    mode = "n",
                    desc = "Fuzzy jump to file/dir",
                },
            },
        },
        config = function(_, opts)
            require("oil").setup(opts)
            require("features.oil.git").setup()
        end,
    },
}
