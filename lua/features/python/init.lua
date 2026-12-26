-- Python execution, command history, and public workflow actions.
local context = require "features.python.context"
local terminal = require "editor.terminal"
local M = {}

-- Configuration
M.config = {
    python_cmd = "python3",
    shell = vim.o.shell,
    auto_save = true,
    notify = true,
    clear_terminal = true,
    focus_terminal = true,
    keep_history = true,
    max_history = 50,
    terminal = {},
}

-- State
M.state = {
    history = {},
    last_command = nil,
}

-- Utility
local function notify(msg, level)
    if M.config.notify then
        vim.notify("[PyRunner] " .. msg, level or vim.log.levels.INFO)
    end
end

local function get_python()
    return context.resolve(0, M.config.python_cmd).executable
end

local function add_to_history(cmd, execution_context)
    if not M.config.keep_history then
        return
    end
    for i, c in ipairs(M.state.history) do
        if
            c.command == cmd
            and c.context.root == execution_context.root
            and c.context.env.VIRTUAL_ENV == execution_context.env.VIRTUAL_ENV
        then
            table.remove(M.state.history, i)
            break
        end
    end
    table.insert(M.state.history, 1, { command = cmd, context = execution_context })
    if #M.state.history > M.config.max_history then
        table.remove(M.state.history)
    end
end

M.terminal = terminal
function M.toggle_terminal()
    terminal.toggle(vim.bo.buftype ~= "terminal" and context.resolve(0, M.config.python_cmd) or nil)
end
M.close_terminal = terminal.close

local function execute(cmd, message, execution_context)
    execution_context = execution_context or context.resolve(0, M.config.python_cmd)
    add_to_history(cmd, execution_context)
    M.state.last_command = cmd
    M.state.last_context = execution_context
    notify(message)
    terminal.send(cmd, execution_context)
end

local function save_source(buf)
    if not M.config.auto_save or not vim.bo[buf].modified then
        return true
    end
    local ok, err = pcall(vim.api.nvim_buf_call, buf, function()
        vim.cmd.write()
    end)
    if not ok then
        notify(tostring(err), vim.log.levels.ERROR)
        return false
    end
    return true
end

function M.save(buf)
    return save_source(buf == 0 and vim.api.nvim_get_current_buf() or buf)
end

-- Execution
-- Run the pytest test or class at the cursor; scope "file" runs the whole file.
function M.run_test(scope)
    if vim.bo.filetype ~= "python" then
        return notify("Tests run from Python buffers", vim.log.levels.WARN)
    end
    local target = require("features.python.pytest").target(0, scope)
    if not target or not M.save(0) then
        return
    end
    local execution_context = context.resolve(0, M.config.python_cmd)
    local cmd =
        string.format("%s -m pytest %s", vim.fn.shellescape(execution_context.executable), vim.fn.shellescape(target))
    execute(cmd, "Testing: " .. vim.fs.basename(target), execution_context)
end

function M.run_file(path)
    path = path or vim.api.nvim_buf_get_name(0)
    if path == "" then
        return notify("No file to run", vim.log.levels.WARN)
    end
    path = vim.fn.fnamemodify(path, ":p")
    local source = vim.fn.bufnr(path)
    if source > 0 and vim.api.nvim_buf_is_loaded(source) and vim.api.nvim_buf_get_name(source) == path then
        if not save_source(source) then
            return
        end
    end
    local execution_context = context.resolve(path, M.config.python_cmd)
    local cmd = string.format(
        "%s %s",
        vim.fn.shellescape(execution_context.executable),
        vim.fn.shellescape(vim.fn.fnamemodify(path, ":p"))
    )
    execute(cmd, "Running: " .. vim.fn.fnamemodify(path, ":t"), execution_context)
end

function M.run_code(code)
    if not code or code:match "^%s*$" then
        return notify("Empty code", vim.log.levels.WARN)
    end
    local escaped = vim.fn.shellescape("exec(" .. vim.json.encode(code) .. ")")
    local cmd = string.format("%s -c %s", vim.fn.shellescape(get_python()), escaped)
    execute(cmd, "Running snippet")
end

function M.run_selection(args)
    local lines
    if args and args.range and args.range > 0 then
        lines = vim.api.nvim_buf_get_lines(0, args.line1 - 1, args.line2, false)
    else
        local start, finish = vim.fn.getpos "'<", vim.fn.getpos "'>"
        if start[2] == 0 or finish[2] == 0 then
            return notify("No selection", vim.log.levels.WARN)
        end
        local mode = vim.fn.visualmode()
        lines = vim.fn.getregion(start, finish, { type = mode ~= "" and mode or "v" })
    end
    M.run_code(table.concat(lines, "\n"))
end

function M.run_line()
    local line = vim.api.nvim_get_current_line()
    if not line or line:match "^%s*$" then
        return notify("Empty line", vim.log.levels.WARN)
    end
    M.run_code(line)
end

function M.run_interactive()
    local cmd = vim.fn.shellescape(get_python())
    execute(cmd, "Starting Python REPL")
end

function M.run_with_args(args)
    local api = vim.api
    local source = api.nvim_get_current_buf()
    local path = api.nvim_buf_get_name(source)
    if path == "" then
        return notify("No file", vim.log.levels.WARN)
    end
    local execution_context = context.resolve(source, M.config.python_cmd)
    local python = execution_context.executable
    local function run(argline)
        if not api.nvim_buf_is_loaded(source) or api.nvim_buf_get_name(source) ~= path then
            return notify("The source buffer was closed or renamed. Run :PyRunArgs again.", vim.log.levels.WARN)
        end
        if not save_source(source) then
            return
        end
        local cmd = string.format("%s %s %s", vim.fn.shellescape(python), vim.fn.shellescape(path), argline)
        execute(cmd, "Running with args: " .. argline, execution_context)
    end
    if args then
        run(args)
    else
        vim.ui.input({
            prompt = "Arguments: ",
        }, function(input)
            if input then
                run(input)
            end
        end)
    end
end

function M.repeat_last()
    if not M.state.last_command then
        return notify("No previous command", vim.log.levels.WARN)
    end
    notify "Repeating last command"
    terminal.send(M.state.last_command, M.state.last_context)
end

function M.run_from_history()
    if #M.state.history == 0 then
        return notify("No history", vim.log.levels.WARN)
    end
    vim.ui.select(M.state.history, {
        prompt = "Select command:",
        format_item = function(item)
            return vim.fs.basename(item.context.root)
                .. ": "
                .. vim.fn.strcharpart(item.command, 0, 60)
                .. (#item.command > 60 and "..." or "")
        end,
    }, function(choice)
        if choice then
            M.state.last_command = choice.command
            M.state.last_context = choice.context
            terminal.send(choice.command, choice.context)
        end
    end)
end

function M.clear_history()
    M.state.history = {}
    notify "History cleared"
end

-- Setup
function M.setup(opts)
    M.config = vim.tbl_deep_extend("force", M.config, opts or {})
    terminal.setup({
        shell = M.config.shell,
        terminal = M.config.terminal,
        clear_terminal = M.config.clear_terminal,
        focus_terminal = M.config.focus_terminal,
    })
    require "features.python.commands"(M)
end

return M
