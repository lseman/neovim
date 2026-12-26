local M = {}
local busy = false

-- Rustup installs a proxy for every tool, including components it does not have.
local function usable(path, dir)
    local target = vim.uv.fs_realpath(path)
    if not target or vim.fs.basename(target) ~= "rustup" then
        return true
    end
    -- Toolchain overrides depend on the directory.
    local cwd = vim.fn.isdirectory(dir) == 1 and dir or nil
    local ok, process = pcall(vim.system, { target, "which", vim.fs.basename(path) }, { cwd = cwd })
    return ok and process:wait(2000).code == 0
end

function M.executable(tool, source)
    local path = type(source) == "string" and source or vim.api.nvim_buf_get_name(source or 0)
    local dir = path ~= "" and vim.fs.dirname(vim.fn.fnamemodify(path, ":p")) or vim.fn.getcwd()
    if tool.project == "python" then
        local venv = require("features.python.environment").find(dir)
        local candidate = venv and vim.fs.joinpath(venv, "bin", tool.command)
        if candidate and vim.fn.executable(candidate) == 1 then
            return candidate, "project environment"
        end
    elseif tool.project == "node" then
        for parent in vim.fs.parents(vim.fs.joinpath(dir, "__tool__")) do
            local candidate = vim.fs.joinpath(parent, "node_modules", ".bin", tool.command)
            if vim.fn.executable(candidate) == 1 then
                return candidate, "project node_modules"
            end
        end
    end
    local found = vim.fn.exepath(tool.command)
    if found ~= "" and usable(found, dir) then
        return found, "PATH"
    end
    local settings = package.loaded["mason.settings"]
    local root = settings and settings.current.install_root_dir or vim.fs.joinpath(vim.fn.stdpath "data", "mason")
    local candidate = vim.fs.joinpath(root, "bin", tool.command)
    if vim.fn.executable(candidate) == 1 then
        return candidate, "Mason"
    end
end

-- Keep project-sensitive command selection at process launch, after root discovery.
function M.lsp_command(name, command)
    local tool = assert(require("editor.tools.catalog").servers[name])
    local original = vim.deepcopy(command)
    return function(dispatchers, config)
        local cmd = vim.deepcopy(original)
        local source = vim.fs.joinpath(config.root_dir or config.cmd_cwd or vim.fn.getcwd(), "__lsp__")
        cmd[1] = M.executable(tool, source) or original[1]
        return vim.lsp.rpc.start(cmd, dispatchers, {
            cwd = config.cmd_cwd or config.root_dir,
            env = config.cmd_env,
            detached = config.detached,
        })
    end
end

function M.formatter_enabled(name, source)
    local spec = require("editor.tools.catalog").formatters[name]
    if not spec or not spec.root_markers then
        return true
    end
    local path = type(source) == "string" and source or vim.api.nvim_buf_get_name(source or 0)
    local dir = path ~= "" and vim.fs.dirname(vim.fn.fnamemodify(path, ":p")) or vim.fn.getcwd()
    return vim.fs.find(spec.root_markers, { upward = true, path = dir })[1] ~= nil
end

function M.plan(source)
    return require "editor.tools.plan"(source, M)
end

function M.info()
    local lines = {
        "Tools for project: " .. require("editor.root").get(),
        "Only missing selected tools are installed; available fallbacks satisfy their formatter chain.",
    }
    for _, item in ipairs(M.plan()) do
        lines[#lines + 1] = string.format(
            "[%s] %s: %s",
            item.status,
            item.command,
            item.path and (item.path .. " (" .. item.provider .. ")")
                or (item.package and ("Mason: " .. item.package) or "install its system toolchain")
        )
        lines[#lines + 1] = "  " .. table.concat(item.roles, ", ")
    end
    vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO, { title = "Tools" })
    return lines
end

function M.install()
    if busy then
        return vim.notify("Tool installation is already in progress", vim.log.levels.INFO)
    end
    local plan = M.plan() -- Capture the project's tool choices before async registry refresh.
    local ok, registry = pcall(require, "mason-registry")
    if not ok then
        return vim.notify("Mason is unavailable: " .. tostring(registry), vim.log.levels.ERROR)
    end
    busy = true
    local pending, installed, failed = 1, 0, 0
    local function done(success)
        if success == true then
            installed = installed + 1
        elseif success == false then
            failed = failed + 1
        end
        pending = pending - 1
        if pending == 0 then
            busy = false
            vim.schedule(function()
                vim.notify(
                    string.format(
                        "Tools: %d installed, %d failed. See :ToolsInfo for availability and manual tools.",
                        installed,
                        failed
                    ),
                    failed > 0 and vim.log.levels.WARN or vim.log.levels.INFO
                )
            end)
        end
    end
    local refreshed, refresh_error = pcall(registry.refresh, function(success)
        if success == false then
            failed = failed + 1
            done()
            return
        end
        for _, item in ipairs(plan) do
            if item.status == "missing" then
                local valid, package = pcall(registry.get_package, item.package)
                if valid and not package:is_installed() and not package:is_installing() then
                    pending = pending + 1
                    local completed = false
                    local function finish(result)
                        if not completed then
                            completed = true
                            done(result)
                        end
                    end
                    local started, err = pcall(package.install, package, {}, function(result)
                        finish(result == true)
                    end)
                    if not started then
                        finish(false)
                        vim.schedule(function()
                            vim.notify(tostring(err), vim.log.levels.ERROR)
                        end)
                    end
                elseif not valid then
                    failed = failed + 1
                    vim.schedule(function()
                        vim.notify("Unknown Mason package: " .. item.package, vim.log.levels.ERROR)
                    end)
                end
            end
        end
        done()
    end)
    if not refreshed then
        done(false)
        vim.notify("Mason registry refresh failed: " .. tostring(refresh_error), vim.log.levels.ERROR)
    end
end

function M.setup()
    vim.api.nvim_create_user_command(
        "ToolsInfo",
        M.info,
        { desc = "Explain configured tool availability and project executables" }
    )
    vim.api.nvim_create_user_command(
        "ToolsInstall",
        M.install,
        { desc = "Install missing configured tools through Mason" }
    )
end

return M
