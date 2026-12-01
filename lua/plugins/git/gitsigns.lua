return {
    "lewis6991/gitsigns.nvim",
    event = "User FilePost",
    opts = {
        signs = {
            add = {
                text = "▎",
            },
            change = {
                text = "▎",
            },
            delete = {
                text = "▁",
            },
            topdelete = {
                text = "▔",
            },
            changedelete = {
                text = "▔",
            },
            untracked = {
                text = "▎",
            },
        },
        signs_staged = {
            add = {
                text = "▎",
            },
            change = {
                text = "▎",
            },
            delete = {
                text = "▁",
            },
            topdelete = {
                text = "▔",
            },
            changedelete = {
                text = "▔",
            },
        },
        signcolumn = false,
        numhl = false,
        linehl = false,
        word_diff = false,
        watch_gitdir = {
            interval = 1000,
            follow_files = true,
        },
        attach_to_untracked = true,
        current_line_blame = true,
        current_line_blame_opts = {
            virt_text = true,
            virt_text_pos = "eol", -- 'eol' | 'overlay' | 'right_align'
            delay = 500,
            ignore_whitespace = true,
            virt_text_priority = 100,
        },
        current_line_blame_formatter = function(name, info)
            local time_str = os.date("%Y-%m-%d %H:%M", info.author_time)

            return {
                { name .. ", ", "GitSignsCurrentLineBlameAuthor" }, -- or just "Comment"
                { time_str .. " - ", "GitSignsCurrentLineBlameTime" },
                { info.abbrev_sha .. " - ", "GitSignsCurrentLineBlameSha" },
                { info.summary or "(no message)", "GitSignsCurrentLineBlameSummary" },
            }
        end,

        sign_priority = 6,
        update_debounce = 100,
        max_file_length = 40000,
        preview_config = {
            border = require("config.ui").border,
            style = "minimal",
            relative = "cursor",
            row = 0,
            col = 1,
            width = 80, -- or 0.8 for relative width
        },

        on_attach = function(bufnr)
            local gs = require "gitsigns"

            if vim.b[bufnr].notebook_view then
                return false -- The projection is not the notebook's JSON text.
            end

            local function map(mode, lhs, rhs, desc, opts)
                vim.keymap.set(
                    mode,
                    lhs,
                    rhs,
                    vim.tbl_extend("force", {
                        buffer = bufnr,
                        desc = "Gitsigns: " .. desc,
                    }, opts or {})
                )
            end

            -- Navigation (smart: skips when in diff mode)
            if not vim.b[bufnr].notebook_view then
                map("n", "]c", function()
                    if vim.wo.diff then
                        return "]c"
                    end
                    local count = vim.v.count1
                    vim.schedule(function()
                        gs.nav_hunk("next", { count = count })
                    end)
                    return "<Ignore>"
                end, "Next Hunk", { expr = true })

                map("n", "[c", function()
                    if vim.wo.diff then
                        return "[c"
                    end
                    local count = vim.v.count1
                    vim.schedule(function()
                        gs.nav_hunk("prev", { count = count })
                    end)
                    return "<Ignore>"
                end, "Prev Hunk", { expr = true })
            end

            -- Actions
            map("n", "<leader>ghs", gs.stage_hunk, "Stage Hunk")
            map("n", "<leader>ghr", gs.reset_hunk, "Reset Hunk")
            map("v", "<leader>ghs", function()
                gs.stage_hunk({ vim.fn.line ".", vim.fn.line "v" })
            end, "Stage Selection")
            map("v", "<leader>ghr", function()
                gs.reset_hunk({ vim.fn.line ".", vim.fn.line "v" })
            end, "Reset Selection")

            map("n", "<leader>ghS", gs.stage_buffer, "Stage Buffer")
            map("n", "<leader>ghu", gs.undo_stage_hunk, "Undo Stage Hunk")
            map("n", "<leader>ghR", gs.reset_buffer, "Reset Buffer")

            map("n", "<leader>ghp", gs.preview_hunk_inline, "Preview Hunk Inline") -- ← many prefer inline in 2025+
            -- or gs.preview_hunk() for classic popup

            map("n", "<leader>ghb", function()
                gs.blame_line({
                    full = true,
                })
            end, "Blame Line (full)")
            map("n", "<leader>uB", gs.toggle_current_line_blame, "Toggle Line Blame")

            map("n", "<leader>ghd", gs.diffthis, "Diff This")
            map("n", "<leader>ghD", function()
                gs.diffthis "~"
            end, "Diff This ~")

            map("n", "<leader>uD", gs.toggle_deleted, "Toggle Show Deleted")

            -- Text object (very useful)
            map({ "o", "x" }, "ih", ":<C-U>Gitsigns select_hunk<CR>", "GitSigns Hunk")
        end,
    },

    config = function(_, opts)
        require("gitsigns").setup(opts)
    end,
}
