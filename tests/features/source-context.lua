local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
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
-- Explicit file runs save the target buffer, including hidden relative paths.
api.nvim_set_current_buf(a)
api.nvim_buf_set_lines(a, 0, -1, false, { "unsaved a" })
runner.run_file(temp .. "/b/analysis.py")
assert(vim.fn.readfile(temp .. "/b/analysis.py")[1] == "b")
assert(vim.fn.readfile(temp .. "/a/analysis.py")[1] == "a" and vim.bo[a].modified)
assert(api.nvim_get_current_buf() == a and sent:find("/b/analysis.py", 1, true))
local cwd = vim.fn.getcwd()
vim.cmd.cd(temp)
api.nvim_buf_set_lines(b, 0, -1, false, { "updated b" })
runner.run_file "b/analysis.py"
assert(vim.fn.readfile(temp .. "/b/analysis.py")[1] == "updated b")
vim.cmd.cd(cwd)
vim.fn.writefile({ "unloaded target" }, temp .. "/unloaded.py")
runner.run_file(temp .. "/unloaded.py")
assert(vim.fn.readfile(temp .. "/a/analysis.py")[1] == "a" and vim.bo[a].modified)
local previous = sent
local group = api.nvim_create_augroup("RunFileWriteFailure", { clear = true })
api.nvim_create_autocmd("BufWritePre", {
    group = group,
    buffer = b,
    callback = function()
        error "injected write failure"
    end,
})
api.nvim_buf_set_lines(b, 0, -1, false, { "not saved" })
runner.run_file(temp .. "/b/analysis.py")
assert(sent == previous and vim.bo[b].modified, "a failed target write prevents execution")
api.nvim_del_augroup_by_id(group)
runner.run_file()
assert(vim.fn.readfile(temp .. "/a/analysis.py")[1] == "unsaved a", "implicit runs still save the current file")
vim.bo[b].modified = false
vim.fn.delete(temp, "rf")
print "PASS: isolated notebook saves, legacy loading, and source-bound Python arguments and target-aware file saves"
