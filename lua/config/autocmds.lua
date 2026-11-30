local M = {}

function M.setup()
    -- Utility functions
    local create_group = vim.api.nvim_create_augroup
    local autocmd = vim.api.nvim_create_autocmd

    local function group(name)
        return create_group(name, {
            clear = true,
        })
    end

    -- ============================================================
    -- User FilePost: fires after UIEnter + real file buffer.
    -- All plugins subscribe to this instead of scattered events.
    -- ============================================================
    local file_post_group = group "NvFilePost"
    if not vim.g.config_file_post then
        autocmd({ "UIEnter", "BufReadPost", "BufNewFile" }, {
            group = file_post_group,
            callback = function(args)
                if args.event == "UIEnter" then
                    vim.g.ui_entered = true
                end
                local file = vim.api.nvim_buf_get_name(args.buf)
                if file == "" or vim.bo[args.buf].buftype ~= "" or not vim.g.ui_entered then
                    return
                end
                vim.g.config_file_post = true
                vim.api.nvim_exec_autocmds("User", { pattern = "FilePost", modeline = false })
                vim.api.nvim_del_augroup_by_name "NvFilePost"
            end,
        })
    end

    -- Terminal and cursor settings
    autocmd("ExitPre", {
        group = group "Exit",
        command = "set guicursor=a:ver90",
        desc = "Set cursor back to beam when leaving Neovim",
    })

    -- Kitty terminal configuration
    local kitty = {
        set_spacing = function(padding, margin)
            if vim.fn.executable "kitty" == 1 and vim.env.KITTY_PID then
                vim.system({
                    "kitty",
                    "@",
                    "set-spacing",
                    string.format("padding=%d", padding),
                    string.format("margin=%d", margin),
                }, {
                    text = true,
                })
            end
        end,
    }

    local kitty_group = group "KittyConfig"
    autocmd("VimEnter", {
        group = kitty_group,
        callback = function()
            kitty.set_spacing(0, 0)
        end,
        desc = "Remove Kitty padding/margin on enter",
    })

    autocmd("VimLeavePre", {
        group = kitty_group,
        callback = function()
            kitty.set_spacing(20, 10)
        end,
        desc = "Restore Kitty padding/margin on leave",
    })

    -- Each commit or rebase message is new, so an old position is meaningless there.
    local fresh_filetypes = { gitcommit = true, gitrebase = true, hgcommit = true, svn = true }
    local function restore_cursor(buf)
        if vim.bo[buf].buftype ~= "" or fresh_filetypes[vim.bo[buf].filetype] then
            return
        end
        local mark = vim.api.nvim_buf_get_mark(buf, '"')
        if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(buf) then
            pcall(vim.api.nvim_win_set_cursor, 0, mark)
        end
    end

    -- Whitespace is significant in patches and mail signatures, and two trailing
    -- spaces are a hard line break in Markdown/Quarto.
    local whitespace_filetypes = { markdown = true, quarto = true, diff = true, gitsendemail = true, mail = true }
    local function may_trim(buf)
        if vim.bo[buf].binary or whitespace_filetypes[vim.bo[buf].filetype] then
            return false
        end
        local editorconfig = vim.b[buf].editorconfig
        if type(editorconfig) == "table" and editorconfig.trim_trailing_whitespace == "false" then
            return false
        end
        -- Format toggles, exclusions, and resource guards apply to every save-time rewrite.
        return require("editor.format").decision(buf, "save").allowed
    end

    -- Standard editor behavior
    autocmd("TextYankPost", {
        group = group "HighlightYank",
        callback = function()
            (vim.hl.hl_op or vim.hl.on_yank)({
                higroup = "IncSearch",
                timeout = 200,
            })
        end,
        desc = "Highlight yanked text",
    })

    autocmd("BufWritePre", {
        group = group "TrimTrailingWhitespace",
        pattern = "*",
        callback = function(args)
            if not may_trim(args.buf) then
                return
            end
            vim.api.nvim_buf_call(args.buf, function()
                local view = vim.fn.winsaveview()
                local search = vim.fn.getreg "/"
                local search_type = vim.fn.getregtype "/"

                vim.cmd [[keepjumps keeppatterns silent! %s/\s\+$//e]]

                vim.fn.setreg("/", search, search_type)
                vim.fn.winrestview(view)
            end)
        end,
        desc = "Trim trailing whitespace on save",
    })

    autocmd("FileType", {
        group = group "FormatOptions",
        pattern = "*",
        callback = function()
            vim.opt_local.formatoptions:remove({ "c", "r", "o" })
        end,
        desc = "Do not continue comments on new lines",
    })

    -- Prose filetypes: enable wrap, linebreak, and spell
    autocmd("FileType", {
        group = group "ProseOptions",
        pattern = { "markdown", "quarto", "tex", "text", "gitcommit" },
        callback = function()
            vim.opt_local.wrap = true
            vim.opt_local.linebreak = true
            vim.opt_local.spell = true
        end,
        desc = "Enable wrapping, linebreaks, and spell check for prose filetypes",
    })

    -- Restore once the buffer is displayed, when its filetype is known.
    local cursor_group = group "RestoreCursor"
    autocmd("BufReadPost", {
        group = cursor_group,
        callback = function(args)
            vim.api.nvim_clear_autocmds({ group = cursor_group, event = "BufWinEnter", buffer = args.buf })
            autocmd("BufWinEnter", {
                group = cursor_group,
                buffer = args.buf,
                callback = function()
                    -- bufload() first shows the buffer in a temporary autocommand window.
                    if vim.fn.win_gettype() == "autocmd" then
                        return
                    end
                    restore_cursor(args.buf)
                    return true -- Once per read.
                end,
                desc = "Restore cursor position",
            })
        end,
        desc = "Schedule cursor restore for a newly read buffer",
    })

    autocmd({ "FocusGained", "TermClose", "TermLeave" }, {
        group = group "CheckTime",
        command = "checktime",
        desc = "Check if file changed externally",
    })

    autocmd("VimResized", {
        group = group "AutoResize",
        command = "wincmd =",
        desc = "Auto-resize windows",
    })
end

return M
