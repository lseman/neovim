-- One subprocess and one owned Jupyter kernel per notebook view.
local M = {}
local source = debug.getinfo(1, "S").source:sub(2)
local bridge = vim.fs.joinpath(vim.fn.fnamemodify(source, ":p:h:h:h"), "python", "bridge.py")
local workers = {}

function M.project_python(path)
    for dir in vim.fs.parents(path) do
        for _, name in ipairs({ ".venv", "venv", ".env", "env" }) do
            local python = vim.fs.joinpath(dir, name, "bin", "python")
            if vim.fn.executable(python) == 1 then
                return python
            end
        end
    end
end

function M.send(worker, command)
    assert(not worker.closed, "Notebook kernel is stopped")
    vim.fn.chansend(worker.job, vim.json.encode(command) .. "\n")
end

local function interpreter(option)
    return (type(option) == "function" and option() or option) or vim.fn.exepath "python3"
end

function M.discover(option, cwd, callback)
    local python = interpreter(option)
    assert(
        type(python) == "string" and vim.fn.executable(python) == 1,
        "Configure a Python interpreter with jupyter-client"
    )
    vim.system(
        { python, bridge, "--list-kernels" },
        { cwd = cwd, text = true, timeout = 5000 },
        vim.schedule_wrap(function(result)
            local ok, specs = pcall(vim.json.decode, result.stdout or "")
            if result.code == 0 and ok and type(specs) == "table" then
                callback(specs)
            else
                callback(nil, vim.trim(result.stderr or ""))
            end
        end)
    )
end

function M.start(options, receive, exited)
    local worker = { closed = false, stderr = {}, partial = "" }
    local python = interpreter(options.python)
    assert(python ~= "" and vim.fn.executable(python) == 1, "Configure a Python interpreter with jupyter-client")
    worker.python = python
    local command = {
        python,
        "-u",
        bridge,
        "--kernel",
        options.kernel,
        "--cwd",
        options.cwd,
        "--timeout",
        tostring(options.timeout or 30),
    }
    if options.kernel_python then
        vim.list_extend(command, { "--kernel-python", options.kernel_python })
    end
    worker.job = vim.fn.jobstart(command, {
        on_stdout = function(_, data)
            for index, chunk in ipairs(data) do
                if index == 1 then
                    worker.partial = worker.partial .. chunk
                else
                    local line = worker.partial
                    worker.partial = chunk
                    if line ~= "" and not worker.closed then
                        local ok, event = pcall(vim.json.decode, line)
                        if ok and type(event) == "table" and type(event.event) == "string" then
                            receive(event)
                        else
                            receive({
                                event = "fatal",
                                message = "Invalid kernel bridge response: " .. line:sub(1, 200),
                            })
                        end
                    end
                end
            end
        end,
        on_stderr = function(_, data)
            for _, line in ipairs(data) do
                if line ~= "" and #worker.stderr < 20 then
                    worker.stderr[#worker.stderr + 1] = line
                end
            end
        end,
        on_exit = function(_, code)
            local expected = worker.closed
            worker.closed = true
            workers[worker] = nil
            exited(code, table.concat(worker.stderr, "\n"), expected)
        end,
    })
    assert(worker.job > 0, "Could not launch notebook kernel bridge")
    workers[worker] = true
    return worker
end

function M.stop(worker)
    if not worker or worker.closed then
        return
    end
    -- The channel may have closed before its exit callback reaches Neovim.
    pcall(M.send, worker, { op = "shutdown" })
    worker.closed = true
    vim.defer_fn(function()
        if vim.fn.jobwait({ worker.job }, 0)[1] == -1 then
            vim.fn.jobstop(worker.job)
        end
    end, 5000)
end

function M.stop_all()
    local jobs = {}
    for worker in pairs(workers) do
        M.stop(worker)
        jobs[#jobs + 1] = worker.job
    end
    if #jobs > 0 then
        local statuses = vim.fn.jobwait(jobs, 2000)
        for index, status in ipairs(statuses) do
            if status == -1 then
                vim.fn.jobstop(jobs[index])
            end
        end
    end
end

return M
