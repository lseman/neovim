-- Picker layouts and per-source options.

-- Snacks binds Ctrl-Q to "send to quickfix". In the explorer it must quit, as everywhere else.
local quit = {
    function()
        require("editor.actions").quit()
    end,
    mode = { "n", "i", "x" },
    desc = "Quit (confirm if modified)",
}

return {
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
                input = {
                    keys = { ["<c-q>"] = quit },
                },
                list = {
                    keys = {
                        ["<c-q>"] = quit,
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
}
