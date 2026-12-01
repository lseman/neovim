-- The Jupyter bridge is an ordinary process, not a Neovim remote-plugin host.
local M = {}

function M.python()
    for _, name in ipairs({ "notebook-python", "python-host" }) do
        local path = vim.fs.joinpath(vim.fn.stdpath "data", name, "bin", "python")
        if vim.fn.executable(path) == 1 then
            return path
        end
    end
    return vim.fn.exepath "python3"
end

return M
