-- The Jupyter bridge is an ordinary process, not a Neovim remote-plugin host.
local M = {}
local checked = {}
local installing, prompting = false, false

local function managed_python()
    return vim.fs.joinpath(vim.fn.stdpath "data", "notebook-python", "bin", "python")
end

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, { title = "Notebook setup" })
end

-- Probe the actual interpreter rather than relying on a `jupyter` command on PATH.
function M.check(python, modules)
    if not python or python == "" or vim.fn.executable(python) ~= 1 then
        return false, "Python is unavailable"
    end
    local key = python .. "\0" .. table.concat(modules, ",")
    if checked[key] and vim.uv.now() - checked[key] < 30000 then
        return true
    end
    local command = {
        python,
        "-c",
        "import importlib, sys; [importlib.import_module(m) for m in sys.argv[1:]]",
    }
    vim.list_extend(command, modules)
    local result = vim.system(command, { text = true, timeout = 5000 }):wait()
    if result.code == 0 then
        checked[key] = vim.uv.now()
        return true
    end
    return false, vim.trim(result.stderr or "")
end

local function offer(python, project)
    if installing then
        notify "Notebook dependencies are being installed; run the cell again when setup finishes."
        return
    end
    if prompting then
        return
    end
    prompting = true
    local packages = project and { "ipykernel>=6,<8" } or { "jupyter-client>=8,<9", "ipykernel>=6,<8" }
    local target = project and python or managed_python()
    vim.ui.select({ "Install", "Cancel" }, {
        prompt = project and ("Install ipykernel in the selected Python environment? " .. target)
            or ("Install the Jupyter notebook runtime? " .. vim.fs.dirname(vim.fs.dirname(target))),
    }, function(choice)
        prompting = false
        if choice ~= "Install" then
            return
        end
        local uv = vim.fn.exepath "uv"
        local base = vim.fn.exepath "python3"
        local commands = {}
        if not project and vim.fn.executable(target) ~= 1 then
            if base == "" then
                return notify("Install Python 3, then run :NotebookSetup.", vim.log.levels.ERROR)
            end
            local env = vim.fs.dirname(vim.fs.dirname(target))
            commands[#commands + 1] = uv ~= "" and { uv, "venv", "--python", base, env } or { base, "-m", "venv", env }
        end
        local install = uv ~= "" and { uv, "pip", "install", "--python", target } or { target, "-m", "pip", "install" }
        vim.list_extend(install, packages)
        commands[#commands + 1] = install
        installing = true
        notify "Installing notebook dependencies…"
        local function step(index)
            local command = commands[index]
            if not command then
                installing, checked = false, {}
                notify "Notebook runtime installed. Run the cell again to execute it."
                return
            end
            vim.system(
                command,
                { text = true, timeout = 180000 },
                vim.schedule_wrap(function(result)
                    if result.code ~= 0 then
                        installing = false
                        notify(
                            "Notebook setup failed: "
                                .. vim.trim(result.stderr or result.stdout or "")
                                .. (
                                    project and "\nRun the cell again to retry project setup."
                                    or "\nRetry with :NotebookSetup."
                                ),
                            vim.log.levels.ERROR
                        )
                        return
                    end
                    step(index + 1)
                end)
            )
        end
        step(1)
    end)
end

function M.python()
    for _, name in ipairs({ "notebook-python", "python-host" }) do
        local path = vim.fs.joinpath(vim.fn.stdpath "data", name, "bin", "python")
        if vim.fn.executable(path) == 1 then
            return path
        end
    end
    return vim.fn.exepath "python3"
end

function M.install()
    if M.check(managed_python(), { "jupyter_client", "ipykernel" }) then
        return notify("Notebook runtime is ready: " .. managed_python())
    end
    offer(managed_python(), false)
end

function M.ensure(context)
    local modules = { "jupyter_client" }
    local python_kernel = context.kernel == "python3" or context.language == "python"
    if context.kernel == "python3" and not context.kernel_python then
        modules[#modules + 1] = "ipykernel"
    end
    if not M.check(M.python(), modules) then
        offer(managed_python(), false)
        return false
    end
    if python_kernel and context.kernel_python and not M.check(context.kernel_python, { "ipykernel" }) then
        offer(context.kernel_python, true)
        return false
    end
    return true
end

return M
