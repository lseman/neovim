local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local managed = vim.fn.stdpath "data" .. "/notebook-python/bin/python"
local available, modules, commands, messages = {}, {}, {}, {}
local uv = "/test/uv"
vim.fn.executable = function(path)
    return available[path] and 1 or 0
end
vim.fn.exepath = function(name)
    return name == "uv" and uv or name == "python3" and "/test/python3" or ""
end
local fail_install = false
vim.system = function(command, _, callback)
    commands[#commands + 1] = command
    assert(callback, "dependency checks must be asynchronous")
    if command[2] == "-c" then
        local ready = true
        for index = 4, #command do
            ready = ready and (modules[command[1]] or {})[command[index]] == true
        end
        callback({ code = ready and 0 or 1 })
    else
        callback({ code = fail_install and 1 or 0, stderr = fail_install and "offline" or "" })
    end
end
vim.notify = function(message)
    messages[#messages + 1] = message
end
local prompt, prompts = nil, 0
vim.ui.select = function(_, opts, callback)
    prompts = prompts + 1
    prompt = { opts = opts, callback = callback }
end
local setup = require "config.notebook"
local function ensure(ctx)
    local result
    setup.ensure(ctx, function(ready)
        result = ready
        return true
    end)
    assert(vim.wait(1000, function()
        return result ~= nil
    end))
    return result
end
local context = { kernel = "python3", language = "python" }
assert(ensure(context) == false and prompts == 1)
assert(#commands == 0, "missing dependencies must not install without consent")
assert(ensure(context) == false and prompts == 1, "repeated runs share one setup prompt")
prompt.callback "Cancel"
assert(#commands == 0)
setup.install()
prompt.callback "Install"
assert(vim.wait(1000, function()
    return #commands == 2 and messages[#messages]:find("installed", 1, true)
end))
assert(
    vim.deep_equal(
        commands[1],
        { "/test/uv", "venv", "--python", "/test/python3", vim.fs.dirname(vim.fs.dirname(managed)) }
    )
)
assert(
    vim.deep_equal(
        commands[2],
        { "/test/uv", "pip", "install", "--python", managed, "jupyter-client>=8,<9", "ipykernel>=6,<8" }
    )
)
available[managed] = true
modules[managed] = { jupyter_client = true, ipykernel = true }
local ready_count = 0
local function checked(ready)
    assert(ready)
    ready_count = ready_count + 1
    return true
end
setup.ensure(context, checked)
setup.ensure(context, checked)
assert(ready_count == 0 and #commands == 3, "concurrent requests share a nonblocking probe")
assert(vim.wait(1000, function()
    return ready_count == 2
end))
local before = #commands
assert(ensure(context) and #commands == before, "successful probes are cached")
local project = "/project with spaces/.venv/bin/python"
available[project] = true
assert(ensure({ kernel = "python3", kernel_python = project }) == false)
assert(prompt.opts.prompt:find(project, 1, true))
before = #commands
prompt.callback "Install"
assert(vim.wait(1000, function()
    return messages[#messages]:find("installed", 1, true)
end))
assert(#commands == before + 1, "project setup does not recreate its environment")
assert(vim.deep_equal(commands[#commands], { "/test/uv", "pip", "install", "--python", project, "ipykernel>=6,<8" }))
assert(
    ensure({ kernel = "julia", language = "julia", kernel_python = project }),
    "non-Python kernels do not need ipykernel"
)
fail_install = true
ensure({ kernel = "python3", kernel_python = project })
prompt.callback "Install"
assert(vim.wait(1000, function()
    return messages[#messages]:find("offline", 1, true)
end))
uv, fail_install = "", false
ensure({ kernel = "python3", kernel_python = project })
prompt.callback "Install"
assert(vim.wait(1000, function()
    return messages[#messages]:find("installed", 1, true)
end))
assert(
    vim.deep_equal(commands[#commands], { project, "-m", "pip", "install", "ipykernel>=6,<8" }),
    "pip fallback targets the selected interpreter"
)
print "PASS: notebook setup consent, cancellation, prompt deduplication, caching, isolated installs, failures, pip fallback, and non-Python kernels"
