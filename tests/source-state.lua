local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local temp = vim.fn.tempname()
for _, dir in ipairs({ "a", "b", "state" }) do
    vim.fn.mkdir(temp .. "/" .. dir, "p")
end
local function open(dir)
    vim.cmd.edit(temp .. "/" .. dir .. "/analysis.py")
    api.nvim_buf_set_lines(0, 0, -1, false, { dir })
    return api.nvim_get_current_buf()
end
local a = open "a"
vim.o.hidden = true
local b = open "b"
package.loaded.prompt = {}
local spec = require "plugins.notebooks.molten"
spec[1].config()
vim.g.molten_save_path = temp .. "/state"
local path
for _, command in ipairs({ "MoltenSave", "MoltenLoad" }) do
    api.nvim_create_user_command(command, function(args)
        path = args.args
    end, { nargs = 1 })
end
vim.cmd.MoltenStateSave()
local b_path = path
api.nvim_set_current_buf(a)
vim.cmd.MoltenStateSave()
assert(path ~= b_path)
local a_path = path
vim.cmd.MoltenStateLoad()
assert(path == a_path)
vim.cmd.MoltenStateLoad({ bang = true })
assert(path == temp .. "/state/analysis.json")

local runner = require "features.python"
runner.setup({ notify = false })
local respond
vim.ui.input = function(_, callback)
    respond = callback
end
local sent
runner.terminal.send = function(cmd)
    sent = cmd
end
local original_exepath = vim.fn.exepath
vim.fn.exepath = function()
    return api.nvim_get_current_buf() == a and "/project-a/python" or "/project-b/python"
end
vim.cmd.PyRunArgs()
api.nvim_set_current_buf(b)
respond "--example"
vim.fn.exepath = original_exepath
assert(vim.fn.readfile(temp .. "/a/analysis.py")[1] == "a")
assert(vim.bo[b].modified and vim.fn.filereadable(temp .. "/b/analysis.py") == 0)
assert(sent:find("/project-a/python", 1, true) and sent:find("/a/analysis.py", 1, true))
vim.fn.delete(temp, "rf")
print "PASS: isolated notebook saves, legacy loading, and source-bound Python arguments"
