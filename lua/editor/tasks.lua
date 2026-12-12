-- Project-scoped asynchronous commands. Reload keeps active jobs and repeat history.
local M = {}
local tasks, history = {}, {}

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, { title = "Project task" })
end

function M.run(command, opts)
    opts = opts or {}
    local root = opts.root or require("editor.root").get()
    if tasks[root] then
        notify("A task is already running in " .. root, vim.log.levels.WARN)
        return false
    end
    if not command or vim.trim(command) == "" then
        notify("Use :Task <shell command> first", vim.log.levels.WARN)
        return false
    end
    local task = { command = command, root = root, lines = {}, errorformat = opts.errorformat or vim.o.errorformat }
    vim.fn.setqflist({}, " ", { title = command .. " — " .. root, items = {} })
    task.qfid = vim.fn.getqflist({ id = 0 }).id
    tasks[root] = task
    local partial = { stdout = "", stderr = "" }
    local function append(line)
        if #task.lines < 10000 then
            task.lines[#task.lines + 1] = line:gsub("\27%[[%d;]*m", "")
        else
            task.truncated = true
        end
    end
    local function collect(_, lines, stream)
        lines[1] = partial[stream] .. lines[1]
        for i = 1, #lines - 1 do
            append(lines[i]:sub(1, 16384))
            if #lines[i] > 16384 then
                task.truncated = true
            end
        end
        partial[stream] = lines[#lines]:sub(1, 16384)
        if #lines[#lines] > 16384 then
            task.truncated = true
        end
    end
    task.job = vim.fn.jobstart(command, {
        cwd = root,
        on_stdout = collect,
        on_stderr = collect,
        on_exit = function(_, code)
            tasks[root] = nil
            for _, stream in ipairs({ "stdout", "stderr" }) do
                if partial[stream] ~= "" then
                    append(partial[stream])
                end
            end
            -- Parse while anchored to the captured root, then restore the current
            -- directory immediately. fn.chdir preserves window/tab/global scope.
            local cwd = vim.fn.getcwd()
            vim.fn.chdir(root)
            local ok, result = pcall(vim.fn.getqflist, { lines = task.lines, efm = task.errorformat })
            vim.fn.chdir(cwd)
            if not ok then
                notify(tostring(result), vim.log.levels.ERROR)
                return
            end
            local parsed = result.items
            local status = task.cancelled and "cancelled" or ("exit " .. code)
            if task.truncated then
                parsed[#parsed + 1] = { text = "Output truncated (10,000 lines / 16,384 bytes per line)", valid = 0 }
            end
            vim.fn.setqflist({}, "r", { id = task.qfid, title = command .. " (" .. status .. ")", items = parsed })
            notify(command .. ": " .. status, code ~= 0 and not task.cancelled and vim.log.levels.WARN or nil)
        end,
    })
    if task.job <= 0 then
        tasks[root] = nil
        notify("Could not start: " .. command, vim.log.levels.ERROR)
        return false
    end
    history[root] = { command = command, errorformat = task.errorformat }
    notify("Started: " .. command)
    return true
end

function M.repeat_last()
    local root = require("editor.root").get()
    local last = history[root]
    return M.run(last and last.command, { root = root, errorformat = last and last.errorformat })
end

function M.stop()
    local task = tasks[require("editor.root").get()]
    if task then
        task.cancelled = true
        vim.fn.jobstop(task.job)
    else
        notify "No running task in this project"
    end
end

function M.setup()
    vim.api.nvim_create_user_command("Task", function(args)
        if args.args == "" then
            local opts = { root = require("editor.root").get(), errorformat = vim.o.errorformat }
            vim.ui.input({ prompt = "Project command: " }, function(command)
                if command then
                    M.run(command, opts)
                end
            end)
        else
            M.run(args.args)
        end
    end, { nargs = "*", complete = "shellcmd", desc = "Run a shell command in the project root" })
    vim.api.nvim_create_user_command("TaskRepeat", M.repeat_last, { desc = "Repeat this project's last task" })
    vim.api.nvim_create_user_command("TaskStop", M.stop, { desc = "Cancel this project's running task" })
end

return M
