-- Project-scoped asynchronous commands. Reload keeps active jobs and repeat history.
local M = {}
local tasks, history, named = {}, {}, {}

local output_ids, recent = {}, {}
local ticker

function M.status(root)
    return tasks[root] and tasks[root].status or ""
end

function M.running()
    return next(tasks) ~= nil
end

local function refresh_status()
    for _, task in pairs(tasks) do
        local seconds = math.floor((vim.uv.hrtime() - task.started) / 1e9)
        local elapsed = seconds < 60 and (seconds .. "s")
            or string.format("%dm%02ds", math.floor(seconds / 60), seconds % 60)
        task.status = "▶ " .. task.label .. " · " .. elapsed
    end
    if not next(tasks) and ticker then
        ticker:stop()
        ticker:close()
        ticker = nil
    end
    vim.api.nvim_exec_autocmds("User", { pattern = "ProjectTaskChanged", modeline = false })
end

local function start_status()
    if not ticker then
        ticker = assert(vim.uv.new_timer())
        ticker:start(1000, 1000, vim.schedule_wrap(refresh_status))
        ticker:unref()
    end
    refresh_status()
end

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, { title = "Project task" })
end

-- One private, atomically replaced history file per project avoids cross-project races.
local function history_path(root)
    return vim.fs.joinpath(vim.fn.stdpath "state", "tasks", vim.fn.sha256(root) .. ".json")
end

local function remember(root, last)
    local items = recent[root] or {}
    for i, entry in ipairs(items) do
        if entry.command == last.command then
            table.remove(items, i)
            break
        end
    end
    table.insert(items, 1, last)
    items[21] = nil
    recent[root] = items
    history[root] = last
    local path = history_path(root)
    local temporary = path .. "." .. vim.fn.getpid() .. ".tmp"
    local ok, err = pcall(function()
        vim.fn.mkdir(vim.fs.dirname(path), "p", 448)
        assert(vim.fn.writefile({ vim.json.encode(last) }, temporary) == 0)
        assert(vim.uv.fs_chmod(temporary, 384))
        assert(vim.uv.fs_rename(temporary, path))
    end)
    if not ok then
        vim.fn.delete(temporary)
        notify("Could not save task history: " .. tostring(err), vim.log.levels.WARN)
    end
end

local function previous(root)
    if history[root] then
        return history[root]
    end
    local ok, last = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(history_path(root)), "\n"))
    end)
    if ok and type(last) == "table" and type(last.command) == "string" and type(last.errorformat) == "string" then
        history[root] = last
        return last
    end
end

function M.configure(definitions, root)
    named[root or require("editor.root").get()] = vim.deepcopy(definitions)
end

local function definitions(root)
    root = root or require("editor.root").get()
    local available = vim.deepcopy(named[root] or {})
    local runner = vim.fs.joinpath(root, "tests/run")
    if vim.fn.executable(runner) == 1 and vim.fn.filereadable(runner) == 1 then
        available["tests/run"] = available["tests/run"] or "./tests/run"
    end
    -- Only read a regular, bounded manifest. Never evaluate project code to list tasks.
    local file = vim.fs.joinpath(root, "package.json")
    local stat = vim.uv.fs_stat(file)
    if stat and stat.type == "file" and stat.size <= 1024 * 1024 then
        local ok, scripts = pcall(function()
            return vim.json.decode(table.concat(vim.fn.readfile(file), "\n")).scripts
        end)
        if ok and type(scripts) == "table" then
            for key, script in pairs(scripts) do
                if type(key) == "string" and key:match "^[%w_][%w_.:-]*$" and type(script) == "string" then
                    local name = "npm:" .. key
                    available[name] = available[name] or ("npm run " .. vim.fn.shellescape(key))
                end
            end
        end
    end
    require("editor.task_discovery").add(root, available)
    return available
end

function M.run_named(name, opts)
    local definition = definitions(opts and opts.root)[name]
    if type(definition) == "string" then
        definition = { command = definition }
    end
    if type(definition) ~= "table" or type(definition.command) ~= "string" then
        notify("Unknown or invalid project task: " .. tostring(name), vim.log.levels.WARN)
        return false
    end
    return M.run(
        definition.command,
        vim.tbl_extend("force", { errorformat = definition.errorformat, name = name }, opts or {})
    )
end

function M.pick()
    local opts = { root = require("editor.root").get(), errorformat = vim.o.errorformat }
    local available = definitions(opts.root)
    local names = vim.tbl_keys(available)
    table.sort(names)
    if #names == 0 then
        notify 'No named tasks; call require("editor.tasks").configure in a trusted .nvim.lua'
        return
    end
    vim.ui.select(names, {
        prompt = "Project task:",
        format_item = function(name)
            local task = available[name]
            local command = type(task) == "table" and task.command or task
            return name .. "  ·  " .. tostring(command)
        end,
    }, function(name)
        if not name then
            return
        end
        local definition = available[name]
        opts.name = name
        if type(definition) == "string" then
            M.run(definition, opts)
        elseif type(definition) == "table" and type(definition.command) == "string" then
            opts.errorformat = definition.errorformat or opts.errorformat
            M.run(definition.command, opts)
        else
            notify("Invalid project task: " .. name, vim.log.levels.WARN)
        end
    end)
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
    local label = (opts.name or command):gsub("%c", " "):gsub("%%", "%%%%")
    label = vim.fn.strcharpart(label, 0, 40) .. (vim.fn.strchars(label) > 40 and "…" or "")
    local task = {
        command = command,
        root = root,
        lines = {},
        errorformat = opts.errorformat or vim.o.errorformat,
        started = vim.uv.hrtime(),
        label = label,
    }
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
    local finished, update_pending = false, false
    local function publish(status)
        local cwd = vim.fn.getcwd()
        local ok, result = pcall(function()
            vim.fn.chdir(root)
            return vim.fn.getqflist({ lines = task.lines, efm = task.errorformat })
        end)
        vim.fn.chdir(cwd)
        if not ok then
            notify(tostring(result), vim.log.levels.ERROR)
            return
        end
        local parsed = result.items
        if task.truncated then
            parsed[#parsed + 1] = { text = "Output truncated (10,000 lines / 16,384 bytes per line)", valid = 0 }
        end
        -- Never replace another task's list if this list was removed from history.
        if vim.fn.getqflist({ id = task.qfid }).id == task.qfid then
            vim.fn.setqflist({}, "r", { id = task.qfid, title = command .. " (" .. status .. ")", items = parsed })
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
        if not update_pending then
            update_pending = true
            vim.defer_fn(function()
                update_pending = false
                if not finished then
                    publish "running"
                end
            end, 150)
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
            refresh_status()
            for _, stream in ipairs({ "stdout", "stderr" }) do
                if partial[stream] ~= "" then
                    append(partial[stream])
                end
            end
            finished = true
            local status = task.cancelled and "cancelled" or ("exit " .. code)
            publish(status)
            notify(command .. ": " .. status, code ~= 0 and not task.cancelled and vim.log.levels.WARN or nil)
        end,
    })
    if task.job <= 0 then
        tasks[root] = nil
        notify("Could not start: " .. command, vim.log.levels.ERROR)
        return false
    end
    output_ids[root] = task.qfid
    start_status()
    remember(root, { command = command, errorformat = task.errorformat, name = opts.name })
    notify("Started: " .. command)
    return true
end

function M.repeat_last()
    local root = require("editor.root").get()
    local last = previous(root)
    return M.run(
        last and last.command,
        { root = root, errorformat = last and last.errorformat, name = last and last.name }
    )
end

function M.pick_history()
    local root = require("editor.root").get()
    local items = vim.deepcopy(recent[root] or { previous(root) })
    if #items == 0 then
        return notify "No task history for this project"
    end
    vim.ui.select(items, {
        prompt = "Repeat project task",
        format_item = function(item)
            return item.command
        end,
    }, function(item)
        if item then
            M.run(item.command, { root = root, errorformat = item.errorformat, name = item.name })
        end
    end)
end

function M.output()
    local id = output_ids[require("editor.root").get()]
    if id then
        local target = vim.fn.getqflist({ id = id, nr = 0 })
        if target.id ~= id then
            return notify("Task output has expired from quickfix history", vim.log.levels.WARN)
        end
        local delta = target.nr - vim.fn.getqflist({ nr = 0 }).nr
        if delta ~= 0 then
            vim.cmd((delta > 0 and "cnewer " or "colder ") .. math.abs(delta))
        end
    end
    vim.cmd.copen()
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
    vim.api.nvim_create_user_command("TaskRun", function(args)
        M.run_named(args.args)
    end, {
        nargs = 1,
        complete = function(prefix)
            local names = vim.tbl_filter(function(name)
                return vim.startswith(name, prefix)
            end, vim.tbl_keys(definitions()))
            table.sort(names)
            return names
        end,
        desc = "Run a named project task",
    })
    vim.api.nvim_create_user_command("TaskHistory", M.pick_history, { desc = "Pick a recent project command" })
    vim.api.nvim_create_user_command("TaskOutput", M.output, { desc = "Open project task output or quickfix" })
    vim.api.nvim_create_user_command("TaskPick", M.pick, { desc = "Select a named project task" })
    vim.api.nvim_create_user_command("TaskRepeat", M.repeat_last, { desc = "Repeat this project's last task" })
    vim.api.nvim_create_user_command("TaskStop", M.stop, { desc = "Cancel this project's running task" })
end

return M
