-- Debug adapters and launch configurations; the plugin spec owns commands and keys.
local M = {}

local function python_context()
    return require("features.python.context").resolve(0)
end

local function setup_python(dap)
    dap.adapters.python = function(callback, config)
        -- The adapter can live outside the project's Python environment.
        local managed = vim.fs.joinpath(vim.fn.stdpath "data", "notebook-python")
        local bridge = vim.fs.joinpath(managed, "bin", "python")
        local python = vim.g.debugpy_python
        if
            not python
            and vim.fn.executable(bridge) == 1
            and vim.fn.globpath(managed, "lib/python*/site-packages/debugpy/adapter/__main__.py") ~= ""
        then
            python = bridge
        end
        callback({
            type = "executable",
            command = python or config.pythonPath or python_context().executable,
            args = { "-m", "debugpy.adapter" },
        })
    end
    local function launch(name, opts)
        return vim.tbl_extend("force", {
            type = "python",
            request = "launch",
            name = name,
            cwd = function()
                return python_context().root
            end,
            pythonPath = function()
                return python_context().executable
            end,
            console = "internalConsole",
            justMyCode = true,
        }, opts)
    end
    dap.configurations.python = {
        launch("Python: current file", { program = "${file}" }),
        launch("Python: current file with arguments", {
            program = "${file}",
            args = function()
                return require("dap.utils").splitstr(vim.fn.input "Arguments: ")
            end,
        }),
    }
end

local function setup_native(dap)
    -- GDB 14+ speaks the debug adapter protocol itself, so no extra adapter is installed.
    local function adapter(command)
        return { type = "executable", command = command, args = { "--quiet", "--interpreter=dap" } }
    end
    dap.adapters.gdb = adapter "gdb"
    -- rust-gdb adds the standard library's pretty-printers.
    dap.adapters.rust_gdb = function(callback)
        local rust_gdb = require("editor.tools").executable({ command = "rust-gdb" })
        callback(adapter(rust_gdb or "gdb"))
    end

    local function root()
        return require("editor.root").get()
    end
    local function program()
        return require("dap.utils").pick_file({ executables = true, path = root() })
    end
    local function configurations(adapter_name)
        return {
            { type = adapter_name, request = "launch", name = "Launch executable", program = program, cwd = root },
            {
                type = adapter_name,
                request = "launch",
                name = "Launch executable with arguments",
                program = program,
                args = function()
                    return require("dap.utils").splitstr(vim.fn.input "Arguments: ")
                end,
                cwd = root,
            },
            {
                type = adapter_name,
                request = "attach",
                name = "Attach to process",
                pid = function()
                    return require("dap.utils").pick_process()
                end,
                cwd = root,
            },
        }
    end
    dap.configurations.c = configurations "gdb"
    dap.configurations.cpp = configurations "gdb"
    dap.configurations.rust = configurations "rust_gdb"
end

function M.setup()
    local dap = require "dap"
    setup_python(dap)
    setup_native(dap)
end

-- Debug the pytest test, class, or file under the cursor.
function M.python_test()
    if vim.bo.filetype ~= "python" then
        return vim.notify("Test debugging supports Python buffers", vim.log.levels.WARN)
    end
    local target = require("features.python.pytest").target(0)
    if not target or not require("features.python").save(0) then
        return
    end
    local context = python_context()
    require("dap").run({
        type = "python",
        request = "launch",
        name = "pytest: " .. vim.fs.basename(target),
        module = "pytest",
        args = { target },
        cwd = context.root,
        pythonPath = context.executable,
        console = "internalConsole",
        justMyCode = true,
    })
end

return M
