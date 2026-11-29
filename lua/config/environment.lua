-- Pure project environment discovery; never changes Neovim process variables.
local M = {}

function M.find(start_dir)
    for dir in vim.fs.parents(vim.fs.joinpath(start_dir, "__environment__")) do
        for _, name in ipairs({ ".venv", "venv", ".env", "env" }) do
            local path = vim.fs.joinpath(dir, name)
            if vim.fn.executable(vim.fs.joinpath(path, "bin", "python")) == 1 then
                return path
            end
        end
    end
end

return M
