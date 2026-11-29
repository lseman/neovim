-- Resolve execution inputs without changing Neovim's process environment.
local M = {}

function M.resolve(source, command)
    if type(source) ~= "string" then
        local saved = vim.b[source or 0].python_project_context
        if saved and (not command or command == "python3") then
            return saved
        end
    end
    local path = type(source) == "string" and source or vim.api.nvim_buf_get_name(source or 0)
    local dir = path ~= "" and vim.fs.dirname(vim.fn.fnamemodify(path, ":p")) or vim.fn.getcwd()
    local venv = require("config.environment").find(dir)
    local root = vim.fs.root(dir, { "pyproject.toml", "setup.py", "setup.cfg", "_quarto.yml", "_quarto.yaml", ".git" })
        or (venv and vim.fs.dirname(venv))
        or dir
    -- A nested environment can identify a project inside a larger Git checkout.
    if venv and vim.fs.dirname(venv):sub(1, #root + 1) == root .. "/" then
        root = vim.fs.dirname(venv)
    end
    local env = vim.fn.environ()
    if venv then
        env.VIRTUAL_ENV = venv
        local entries = vim.split(env.PATH or "", ":", { plain = true })
        if vim.env.VIRTUAL_ENV then
            local inherited_bin = vim.fs.joinpath(vim.env.VIRTUAL_ENV, "bin")
            entries = vim.tbl_filter(function(entry)
                return entry ~= inherited_bin
            end, entries)
        end
        env.PATH = vim.fs.joinpath(venv, "bin") .. ":" .. table.concat(entries, ":")
    end
    command = command or "python3"
    local local_command = venv and vim.fs.joinpath(venv, "bin", command)
    -- Some environments only provide `python`, including embedded/test environments.
    if command == "python3" and local_command and vim.fn.executable(local_command) == 0 then
        local_command = vim.fs.joinpath(venv, "bin", "python")
    end
    local executable = local_command and vim.fn.executable(local_command) == 1 and local_command
        or vim.fn.exepath(command)
    return { root = root, executable = executable ~= "" and executable or command, env = env, venv = venv }
end

return M
