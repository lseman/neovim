vim.g.snacks_animate = false

return {
    "folke/snacks.nvim",
    lazy = false,
    priority = 1000,

    ---@type snacks.Config
    opts = {
        dashboard = require "features.dashboard",
        bigfile = {
            enabled = false, -- editor.buffer owns content-aware guards without replacing filetypes.
        },
        explorer = {
            enabled = true,
            replace_netrw = false,
            trash = true,
        },
        indent = {
            enabled = true,
        },
        image = {
            enabled = true,
            doc = {
                enabled = true,
                inline = true,
                float = true,
                max_width = 80,
                max_height = 40,
            },
            -- render-markdown.nvim (latex2text) handles $...$/$$...$$ instead;
            -- keeps plot/image display working while avoiding double-rendering.
            math = {
                enabled = false,
            },
            img_dirs = { "img", "images", "assets", "static", "public", "media", "attachments" },
            formats = {
                "png",
                "jpg",
                "jpeg",
                "gif",
                "bmp",
                "webp",
                "tiff",
                "heic",
                "avif",
                "mp4",
                "mov",
                "avi",
                "mkv",
                "webm",
                "pdf",
                "icns",
                "svg",
            },
        },
        input = {
            enabled = true,
        },
        lazygit = {
            enabled = true,
            win = {
                position = "bottom",
                height = 0,
            },
        },
        picker = {
            enabled = true,
            ui_select = true,
            sources = {
                buffers = require("editor.tab_buffers").picker_options(),
                files = {
                    hidden = true,
                    ignored = false,
                },
                grep = {
                    hidden = true,
                    ignored = false,
                    exclude = { ".git" },
                },
                grep_buffers = {
                    hidden = true,
                    ignored = false,
                },
                diagnostics = {
                    layout = {
                        preset = "ivy",
                    },
                },
                diagnostics_buffer = {
                    layout = {
                        preset = "ivy",
                    },
                },
                explorer = {
                    hidden = true,
                    ignored = false,
                    follow_file = true,
                    watch = true,
                    diagnostics = true,
                    git_status = true,
                    auto_close = false,
                    layout = {
                        preset = "sidebar",
                        preview = false,
                    },
                    win = {
                        list = {
                            keys = {
                                ["<CR>"] = "confirm",
                                ["<2-LeftMouse>"] = "confirm",
                                ["<C-s>"] = "edit_split",
                                ["<C-v>"] = "edit_vsplit",
                                ["<C-t>"] = "tab",
                                ["Y"] = {
                                    function(picker)
                                        local item = picker:selected({
                                            fallback = true,
                                        })[1]
                                        if not item or not item.file then
                                            return
                                        end
                                        local path = vim.fn.fnamemodify(item.file, ":p")
                                        vim.fn.setreg("+", path)
                                        vim.notify("Copied: " .. path, vim.log.levels.INFO)
                                    end,
                                    mode = { "n", "x" },
                                },
                            },
                        },
                    },
                },
            },
            layout = {
                preset = "default",
            },
        },
        quickfile = {
            enabled = true,
        },
        profiler = {
            enabled = false, -- rarely used, saves startup time
        },
        scratch = {
            enabled = true,
        },
        scroll = {
            enabled = true,
        },
        scope = {
            enabled = false, -- rarely used, saves startup time
        },
        statuscolumn = {
            enabled = true,
        },
        words = {
            enabled = true,
        },
        notifier = {
            enabled = true,
            timeout = 3000,
            style = "compact",
        },
        terminal = {
            win = {
                position = "bottom",
                height = 0.32,
            },
        },
        toggle = {
            enabled = true,
        },
        zen = {
            enabled = false,
        },
    },

    keys = {
        {
            "<leader>.",
            function()
                Snacks.scratch()
            end,
            desc = "Toggle Scratch Buffer",
        },
        {
            "<leader>S",
            function()
                Snacks.scratch.select()
            end,
            desc = "Select Scratch Buffer",
        },
        {
            "<leader><space>",
            function()
                Snacks.picker.smart({ cwd = require("editor.root").get() })
            end,
            desc = "Smart Find Files",
        },
        {
            "<leader>sf",
            function()
                Snacks.picker.smart({
                    filter = {
                        cwd = true,
                    },
                })
            end,
            desc = "Frecency (cwd)",
        },
        {
            "<leader>sF",
            function()
                Snacks.picker.smart()
            end,
            desc = "Frecency (global)",
        },
        {
            "<leader>e",
            function()
                Snacks.explorer({ cwd = require("editor.root").get() })
            end,
            desc = "File Explorer",
        },
        {
            "<leader>n",
            function()
                Snacks.notifier.show_history()
            end,
            desc = "Notification History",
        },
        {
            "<leader>un",
            function()
                Snacks.notifier.hide()
            end,
            desc = "Dismiss all notifications",
        },
        {
            "<leader>:",
            function()
                Snacks.picker.command_history()
            end,
            desc = "Command History",
        },
        {
            "<leader>ff",
            function()
                Snacks.picker.files({ cwd = require("editor.root").get() })
            end,
            desc = "Find Files",
        },
        {
            "<leader>fg",
            function()
                Snacks.picker.grep({ cwd = require("editor.root").get() })
            end,
            desc = "Grep (project)",
        },
        {
            "<leader>fF",
            function()
                Snacks.picker.files({ cwd = vim.fn.getcwd() })
            end,
            desc = "Find Files (cwd)",
        },
        {
            "<leader>fT",
            function()
                Snacks.terminal.toggle(nil, { cwd = vim.fn.getcwd() })
            end,
            desc = "Terminal (cwd)",
        },
        {
            "<leader>ft",
            function()
                Snacks.terminal.toggle(nil, { cwd = require("editor.root").get() })
            end,
            desc = "Terminal (project)",
        },
        {
            "<leader>sg",
            function()
                Snacks.picker.grep({ cwd = require("editor.root").get() })
            end,
            desc = "Grep (project)",
        },
        {
            "<leader>sG",
            function()
                Snacks.picker.grep({ cwd = vim.fn.getcwd() })
            end,
            desc = "Grep (cwd)",
        },
        {
            "<leader>fb",
            function()
                Snacks.picker.buffers()
            end,
            desc = "Buffers",
        },
        {
            "<leader>fB",
            function()
                Snacks.picker.buffers({
                    title = "All buffers",
                    filter = {
                        filter = function()
                            return true
                        end,
                    },
                    actions = { bufdelete = require("snacks.picker.actions").bufdelete },
                })
            end,
            desc = "All Buffers",
        },
        {
            "<leader>fc",
            function()
                Snacks.picker.files({
                    cwd = vim.fn.stdpath "config",
                })
            end,
            desc = "Config Files",
        },
        {
            "<leader>fG",
            function()
                Snacks.picker.git_files({ cwd = require("editor.root").get() })
            end,
            desc = "Git Files",
        },
        {
            "<leader>fp",
            function()
                Snacks.picker.projects()
            end,
            desc = "Projects",
        },
        {
            "<leader>fr",
            function()
                Snacks.picker.recent()
            end,
            desc = "Recent Files",
        },
        {
            "<leader>fs",
            function()
                Snacks.picker.lsp_symbols()
            end,
            desc = "Document Symbols",
        },
        {
            "<leader>fS",
            function()
                Snacks.picker.lsp_workspace_symbols()
            end,
            desc = "Workspace Symbols",
        },
        {
            "<leader>sB",
            function()
                Snacks.picker.grep_buffers()
            end,
            desc = "Grep Open Buffers",
        },
        {
            "<leader>sw",
            function()
                Snacks.picker.grep_word({ cwd = require("editor.root").get() })
            end,
            mode = { "n", "x" },
            desc = "Word / Selection",
        },
        {
            '<leader>s"',
            function()
                Snacks.picker.registers()
            end,
            desc = "Registers",
        },
        {
            "<leader>s/",
            function()
                Snacks.picker.search_history()
            end,
            desc = "Search History",
        },
        {
            "<leader>sC",
            function()
                Snacks.picker.commands()
            end,
            desc = "Commands",
        },
        {
            "<leader>sD",
            function()
                Snacks.picker.diagnostics_buffer()
            end,
            desc = "Buffer Diagnostics",
        },
        {
            "<leader>sj",
            function()
                Snacks.picker.jumps()
            end,
            desc = "Jumps",
        },
        {
            "<leader>sl",
            function()
                Snacks.picker.loclist()
            end,
            desc = "Location List",
        },
        {
            "<leader>sm",
            function()
                Snacks.picker.marks()
            end,
            desc = "Marks",
        },
        {
            "<leader>sp",
            function()
                Snacks.picker.lazy()
            end,
            desc = "Plugin Spec Search",
        },
        {
            "<leader>sq",
            function()
                Snacks.picker.qflist()
            end,
            desc = "Quickfix List",
        },
        {
            "<leader>sR",
            function()
                Snacks.picker.resume()
            end,
            desc = "Resume Picker",
        },
        {
            "<leader>su",
            function()
                Snacks.picker.undo()
            end,
            desc = "Undo History",
        },
        {
            "<leader>fd",
            function()
                Snacks.picker.diagnostics()
            end,
            desc = "Diagnostics",
        },
        {
            "<leader>fh",
            function()
                Snacks.picker.help()
            end,
            desc = "Help Pages",
        },
        {
            "<leader>fk",
            function()
                Snacks.picker.keymaps()
            end,
            desc = "Keymaps",
        },
        {
            "<leader>fn",
            function()
                Snacks.picker.notifications()
            end,
            desc = "Notifications",
        },
        {
            "<leader>gk",
            function()
                Snacks.picker.git_branches()
            end,
            desc = "Git Branches",
        },
        {
            "<leader>gl",
            function()
                Snacks.picker.git_log()
            end,
            desc = "Git Log",
        },
        {
            "<leader>gL",
            function()
                Snacks.picker.git_log_line()
            end,
            desc = "Git Log Line",
        },
        {
            "<leader>gf",
            function()
                Snacks.picker.git_log_file()
            end,
            desc = "Git Log File",
        },
        {
            "<leader>gd",
            function()
                Snacks.picker.git_diff()
            end,
            desc = "Git Diff (Hunks)",
        },
        {
            "<leader>gs",
            function()
                Snacks.picker.git_status()
            end,
            desc = "Git Status",
        },
        {
            "<leader>cR",
            function()
                Snacks.rename.rename_file()
            end,
            desc = "Rename File",
        },
        {
            "<leader>gb",
            function()
                Snacks.gitbrowse()
            end,
            desc = "Git Browse (line/repo)",
        },
        {
            "<C-g>",
            function()
                local root = Snacks.git.get_root()
                if root then
                    Snacks.lazygit({ cwd = root })
                else
                    vim.notify("Not a git repository", vim.log.levels.WARN)
                end
            end,
            desc = "Lazygit",
        },
        {
            "<leader>lg",
            function()
                local root = Snacks.git.get_root()
                if root then
                    Snacks.lazygit({ cwd = root })
                else
                    vim.notify("Not a git repository", vim.log.levels.WARN)
                end
            end,
            desc = "Lazygit",
        },
        {
            "<leader>nf",
            function()
                Snacks.explorer.reveal()
            end,
            desc = "Reveal File",
        },
    },
    init = function()
        vim.api.nvim_create_autocmd("User", {
            pattern = "VeryLazy",
            callback = function()
                Snacks.toggle
                    .option("spell", {
                        name = "Spelling",
                    })
                    :map "<leader>us"
                Snacks.toggle
                    .option("wrap", {
                        name = "Wrap",
                    })
                    :map "<leader>uw"
                Snacks.toggle
                    .option("relativenumber", {
                        name = "Relative Number",
                    })
                    :map "<leader>uL"
                Snacks.toggle.diagnostics():map "<leader>ud"
                Snacks.toggle.line_number():map "<leader>ul"
                Snacks.toggle
                    .option("conceallevel", {
                        off = 0,
                        on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2,
                        name = "Conceal",
                    })
                    :map "<leader>uc"
                Snacks.toggle.treesitter():map "<leader>uT"
                Snacks.toggle.inlay_hints():map "<leader>uh"
                Snacks.toggle.indent():map "<leader>ug"
                Snacks.toggle.words():map "<leader>uW"
                Snacks.toggle.profiler():map "<leader>uP"
            end,
        })
    end,
    opts_extend = { "sources.default" },
}
