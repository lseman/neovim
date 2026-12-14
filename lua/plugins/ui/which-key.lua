return {
    "folke/which-key.nvim",
    event = "User FilePost",
    opts = {
        preset = "modern",
        delay = function(ctx)
            return ctx.mapping and 120 or 600
        end,
        win = {
            border = require("config.ui").border,
            no_overlap = true,
            padding = require("config.ui").spacing.popup,
            title = true,
            title_pos = "center",
            zindex = 1000,
            wo = {
                winblend = 10,
            },
        },
        layout = {
            width = {
                min = 20,
                max = 50,
            },
            height = {
                min = 6,
                max = 25,
            },
            spacing = 5,
            align = "center",
        },
        sort = { "local", "order", "group", "alphanum", "case", "mod" },
        icons = {
            breadcrumb = "» ",
            separator = "➜ ",
            group = "+ ",
            ellipsis = "…",
            mappings = true,
            colors = true,
        },
        show_help = true,
        show_keys = true,
        disable = {
            filetypes = { "snacks_picker_list", "lazy" },
        },
        plugins = {
            marks = true,
            registers = true,
            spelling = {
                enabled = true,
                suggestions = 20,
            },
            presets = {
                operators = true,
                motions = true,
                text_objects = true,
                windows = true,
                nav = true,
                z = true,
                g = true,
            },
        },
        replace = {
            ["<leader>"] = "SPC",
            ["<space>"] = "SPC",
            ["<cr>"] = "RET",
            ["<tab>"] = "TAB",
            ["<C-"] = "Ctrl+",
            ["<A-"] = "Alt+",
        },
    },
    config = function(_, opts)
        local wk = require "which-key"
        wk.setup(opts)

        wk.add({
            { "<leader>b", group = "󰓩 buffers" },
            { "<leader>c", group = "󰘦 code / lsp" },
            { "<leader>D", group = "debug" },
            { "<leader>d", group = "󰃤 diagnostics" },
            { "<leader>f", group = "󰈞 files" },
            { "<leader>g", group = "󰊢 git" },
            { "<leader>gh", group = "hunks" },
            { "<leader>h", group = "󰞇 harpoon" },
            { "<leader>j", group = "project tasks" },
            { "<leader>k", group = "󰌠 kulala" },
            { "<leader>l", group = "󰗊 lsp progress" },
            { "<leader>m", group = "󰌠 notebooks" },
            { "<leader>n", group = "󰎟 notifications" },
            { "<leader>p", group = "󰏖 python" },
            { "<leader>q", group = "󰗼 quit" },
            { "<leader>?", group = "help / config" },
            { "<leader>T", group = "terminals" },
            { "<leader>mc", group = "cells" },
            { "<leader>mk", group = "kernel" },
            { "<leader>mo", group = "output" },
            { "<leader>r", group = "󰑕 replace" },
            { "<leader>s", group = "󰛔 search" },
            { "<leader>S", group = "sessions" },
            { "<leader>t", group = "󰙅 tabs" },
            { "<leader>u", group = "󰔃 ui / toggles" },
            { "<leader>w", group = "󰖲 write" },
            { "<leader>x", group = "󰒅 lists" },
            { "]", group = "next" },
            { "[", group = "prev" },
            { "g", group = "goto" },
            { "gs", group = "surround", mode = { "n", "x" } },
            { "z", group = "fold / center" },
        })
    end,
}
