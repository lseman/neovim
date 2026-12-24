-- Blink completion preferences; capabilities live under editor/lsp/.
-- Completion configuration for blink.cmp
return function()
    -- ── Source labels ─────────────────────────────────────────────────────────────
    local source_labels = {
        LSP = "[LSP]",
        Snippets = "[Snip]",
        Buffer = "[Buf]",
        Path = "[Path]",
        Cmdline = "[Cmd]",
    }

    local style = vim.g.cmp_style or "default"
    local is_atom = style == "atom" or style == "atom_colored"

    -- ── Border helpers ────────────────────────────────────────────────────────────
    local function get_border(hl_name)
        local style = vim.g.cmp_border_style
        if style == "default" then
            style = nil
        end
        if style == "sharp" then
            style = "single"
        end
        return require("config.ui").border_chars(hl_name, style)
    end

    -- ── Main blink.cmp config ──────────────────────────────────────────────────
    return {
        enabled = function()
            return not require("editor.buffers").is_large(0)
        end,
        keymap = {
            preset = "default",
            ["<Tab>"] = {
                function(cmp)
                    if vim.lsp.inline_completion.get() then
                        return true
                    end

                    if cmp.is_visible() then
                        return cmp.select_next()
                    end
                end,
                "snippet_forward",
                "fallback",
            },
            ["<C-p>"] = { "select_prev", "fallback" },
            ["<C-n>"] = { "select_next", "fallback" },
            ["<M-]>"] = {
                function()
                    vim.lsp.inline_completion.select({ count = 1 })
                end,
                "fallback",
            },
            ["<M-[>"] = {
                function()
                    vim.lsp.inline_completion.select({ count = -1 })
                end,
                "fallback",
            },
            ["<C-b>"] = {
                function(cmp)
                    return cmp.scroll_documentation_up()
                end,
                "fallback",
            },
            ["<C-f>"] = {
                function(cmp)
                    return cmp.scroll_documentation_down()
                end,
                "fallback",
            },
            ["<C-CR>"] = { "accept", "fallback" },
        },

        snippets = {
            preset = "luasnip",
        },

        completion = {
            keyword = {
                range = "prefix",
            },
            list = {
                selection = {
                    preselect = false,
                    auto_insert = false,
                },
            },
            accept = {
                auto_brackets = {
                    enabled = true,
                },
            },
            documentation = {
                auto_show = true,
                auto_show_delay_ms = 150,
                window = {
                    border = get_border "BlinkCmpDocBorder",
                    winhighlight = "Normal:BlinkCmpDoc,FloatBorder:BlinkCmpDocBorder",
                    max_width = 80,
                    max_height = 15,
                },
            },
            ghost_text = {
                enabled = false,
            },
            menu = {
                border = not is_atom and get_border "BlinkCmpMenuBorder" or nil,
                draw = {
                    treesitter = { "lsp" },
                    columns = {
                        { "kind_icon" },
                        { "label", "label_description", gap = 1 },
                        not is_atom and { "source_name" } or nil,
                    },
                    padding = is_atom and 0 or 1,
                },
                max_height = 15,
                scrollbar = false,
                winhighlight = "Normal:BlinkCmpMenu,CursorLine:BlinkCmpMenuSelection,Search:None",
            },
        },

        sources = {
            default = { "lsp", "notebook_python", "notebook_runtime", "snippets", "path", "buffer" },

            transform_items = function(_, items)
                for _, item in ipairs(items) do
                    local label = item.source_name or ""
                    item.source_name = source_labels[label] or string.format("[%s]", label)
                    if is_atom then
                        item.source_name = nil
                    end
                end
                return items
            end,

            providers = {
                notebook_runtime = {
                    name = "Kernel",
                    module = "features.notebook.runtime_completion",
                    async = true,
                    max_items = 12,
                },
                notebook_python = {
                    name = "Notebook",
                    module = "features.notebook.completion",
                    async = true,
                    max_items = 12,
                },
                lsp = {
                    max_items = 12,
                    score_offset = 4,
                },
                snippets = {
                    max_items = 8,
                    score_offset = 2,
                },
                path = {
                    max_items = 8,
                    score_offset = 0,
                },
                buffer = {
                    max_items = 10,
                    score_offset = -2,
                    min_keyword_length = 2,
                },
            },
        },

        appearance = {
            nerd_font_variant = "mono",
        },

        cmdline = {
            enabled = true,
            completion = {
                menu = {
                    auto_show = false,
                },
            },
            sources = {
                default = function()
                    local cmdtype = vim.fn.getcmdtype()
                    if cmdtype == "/" or cmdtype == "?" then
                        return { "buffer" }
                    end
                    if cmdtype == ":" or cmdtype == "@" then
                        return { "path", "cmdline" }
                    end
                    return {}
                end,
            },
        },
    }
end
