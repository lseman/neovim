local M = {}

function M.toggle_explorer()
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

local function smart_quit()
    if require("editor.buffers").has_modified() then
        local choice = vim.fn.confirm("Save changes before quitting?", "&Yes\n&No\n&Cancel", 1)
        if choice == 1 then
            vim.cmd "wqa"
        elseif choice == 2 then
            vim.cmd "qa!"
        end
    else
        vim.cmd "qa"
    end
end

function M.smart_left()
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

function M.smart_right()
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

function M.quit()
    local mode = vim.api.nvim_get_mode().mode
    if mode:find "i" then
        vim.cmd "stopinsert"
    end
    if mode:find "[vV]" then
        vim.cmd.normal({ args = { vim.keycode "<Esc>" }, bang = true })
    end
    vim.schedule(smart_quit)
end

function M.toggle_terminal()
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
end

function M.find_in_files()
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
end

function M.math_popup()
    local ok, nabla = pcall(require, "nabla")
    if not ok then
        vim.notify("nabla is not available", vim.log.levels.WARN)
        return
    end

    nabla.popup({
        border = require("config.ui").border,
    })
end

function M.line_code_action()
    local line = vim.api.nvim_win_get_cursor(0)[1]
    -- Native code_action selects each client's diagnostics and converts them to
    -- protocol objects. An explicit range keeps F9 scoped to the whole line.
    vim.lsp.buf.code_action({
        range = { start = { line, 0 }, ["end"] = { line, #vim.api.nvim_get_current_line() } },
    })
end

return M
