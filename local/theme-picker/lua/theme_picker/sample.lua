-- Standalone child process: configuration is limited to theme styling.
local request = vim.json.decode(table.concat(vim.fn.readfile(arg[1]), "\n"))
vim.opt.runtimepath = request.paths
local palettes = {}
pcall(function()
    require("config.highlight").setup()
end)
for _, name in ipairs(request.names) do
    vim.o.background = request.background
    vim.cmd "highlight clear"
    if pcall(vim.cmd.colorscheme, name) then
        palettes[name] = require("config.ui").palette()
    end
end
vim.fn.writefile({ vim.json.encode(palettes) }, arg[2])
