local M = {}
local config = {
    shell = vim.o.shell,
    clear_terminal = true,
    focus_terminal = true,
    terminal = {
        position = "vertical",
        size = nil,
        float_opts = {
            width = 0.8,
            height = 0.6,
            row = 0.1,
            col = 0.1,
            border = require("config.ui").border,
        },
    },
}
local state = {}
local sessions = {}

-- A window can outlive its terminal buffer and be reused for regular editing.
local function terminal_window()
    local win = state.terminal_win
    return win and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == state.terminal_buf and win or nil
end

local hide
local function select_session(context)
    if not context then
        return
    end
    local identity = { context.root, config.shell, context.executable }
    for _, name in ipairs(vim.fn.sort(vim.tbl_keys(context.env))) do
        identity[#identity + 1] = name .. "=" .. context.env[name]
    end
    local key = table.concat(identity, "\0")
    local selected = sessions[key]
    if selected ~= state then
        hide()
        selected = selected or { context = vim.deepcopy(context) }
        sessions[key] = selected
        state = selected
    end
end

function M.setup(opts)
    config = vim.tbl_deep_extend("force", config, opts or {})
end

function M.status()
    return vim.deepcopy(state)
end

-- Terminal management
local function create_terminal_window()
    local function get_size()
        local s = config.terminal.size
        return type(s) == "function" and s()
            or s
            or math.floor((config.terminal.position == "vertical" and vim.o.columns or vim.o.lines) * 0.5)
    end

    if config.terminal.position == "horizontal" then
        vim.cmd "split"
        vim.cmd("resize " .. get_size())
    elseif config.terminal.position == "vertical" then
        vim.cmd "vsplit"
        vim.cmd("vertical resize " .. get_size())
    elseif config.terminal.position == "tab" then
        vim.cmd "tabnew"
    elseif config.terminal.position == "float" then
        local o = config.terminal.float_opts
        local w = math.max(1, math.min(vim.o.columns - 2, math.floor(vim.o.columns * o.width)))
        local h = math.max(1, math.min(vim.o.lines - 2, math.floor(vim.o.lines * o.height)))
        local row, col = math.floor(vim.o.lines * o.row), math.floor(vim.o.columns * o.col)
        local buf = vim.api.nvim_create_buf(false, true)
        local win = vim.api.nvim_open_win(buf, true, {
            relative = "editor",
            width = w,
            height = h,
            row = row,
            col = col,
            border = o.border,
            style = "minimal",
        })
        return win, buf
    end
    return vim.api.nvim_get_current_win(), nil
end

local function get_terminal()
    local buf, win, job = state.terminal_buf, terminal_window(), state.terminal_job
    local running = job and vim.fn.jobwait({ job }, 0)[1] == -1
    if not (win and vim.api.nvim_win_is_valid(win)) then
        local placeholder
        win, placeholder = create_terminal_window()
        if running and buf and vim.api.nvim_buf_is_valid(buf) then
            vim.api.nvim_win_set_buf(win, buf)
            if placeholder then
                vim.api.nvim_buf_delete(placeholder, { force = true })
            end
        else
            buf = placeholder or vim.api.nvim_create_buf(false, true)
        end
    elseif not running then
        buf = vim.api.nvim_create_buf(false, true)
    end
    local old_buf = state.terminal_buf
    vim.api.nvim_win_set_buf(win, buf)
    state.terminal_buf, state.terminal_win = buf, win
    vim.b[buf].python_project_context = state.context
    if not running then
        local session = state
        local context = session.context
        job = vim.api.nvim_buf_call(buf, function()
            return vim.fn.jobstart({ config.shell }, {
                term = true,
                cwd = context and context.root,
                env = context and context.env,
                on_exit = function(exited_job)
                    if session.terminal_job == exited_job then
                        session.terminal_job = nil
                    end
                end,
            })
        end)
        if job <= 0 then
            state.terminal_job = nil
            error("Could not start Python terminal: " .. config.shell)
        end
        state.terminal_job = job
        if old_buf and old_buf ~= buf and vim.api.nvim_buf_is_valid(old_buf) then
            vim.api.nvim_buf_delete(old_buf, { force = true })
        end
    end
    return buf, win, job
end

function M.send(cmd, context)
    local source_win = vim.api.nvim_get_current_win()
    select_session(context)
    local _, win, job = get_terminal()
    if not job then
        error "Terminal not available"
    end
    if config.clear_terminal then
        vim.api.nvim_chan_send(job, "clear\n")
    end
    vim.api.nvim_chan_send(job, cmd .. "\n")
    if config.focus_terminal and win then
        vim.api.nvim_set_current_win(win)
        vim.cmd "normal! G"
    elseif vim.api.nvim_win_is_valid(source_win) then
        vim.api.nvim_set_current_win(source_win)
    end
end

hide = function()
    local win = terminal_window()
    if win then
        local normal = vim.tbl_filter(function(w)
            return vim.api.nvim_win_get_config(w).relative == ""
        end, vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(win)))
        if #normal == 1 and normal[1] == win then
            -- Keep Neovim's final normal window while hiding its terminal buffer.
            vim.api.nvim_win_set_buf(win, vim.api.nvim_create_buf(true, false))
        else
            vim.api.nvim_win_close(win, false)
        end
    end
    state.terminal_win = nil
end

function M.toggle(context)
    select_session(context)
    if terminal_window() then
        hide()
    else
        get_terminal()
    end
end

function M.close()
    hide()
    if state.terminal_buf and vim.api.nvim_buf_is_valid(state.terminal_buf) then
        vim.api.nvim_buf_delete(state.terminal_buf, { force = true })
    end
    state.terminal_buf, state.terminal_win, state.terminal_job = nil, nil, nil
end

return M
