-- Run with installed Harpoon and Plenary: nvim --headless -u NONE -i NONE -l tests/integration/harpoon-root.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local installed = vim.fn.stdpath "data" .. "/lazy"
local temp = vim.fn.tempname()
vim.env.XDG_DATA_HOME = temp .. "/data"
vim.fn.mkdir(vim.fn.stdpath "data", "p")
vim.opt.rtp:prepend(root)
for _, name in ipairs({ "harpoon", "plenary.nvim" }) do
    vim.opt.rtp:prepend(installed .. "/" .. name)
end
vim.o.hidden = true
vim.fn.mkdir(temp .. "/project/src", "p")
vim.fn.mkdir(temp .. "/elsewhere", "p")
vim.fn.writefile({ "[project]" }, temp .. "/project/pyproject.toml")
for _, name in ipairs({ "a.py", "b.py" }) do
    vim.fn.writefile({ "print(1)" }, temp .. "/project/src/" .. name)
end
vim.cmd.cd(vim.fn.fnameescape(temp .. "/elsewhere"))
vim.cmd.edit(vim.fn.fnameescape(temp .. "/project/src/a.py"))
require("plugins.navigation.harpoon").config()
local harpoon = require "harpoon"
harpoon:list():add()
vim.cmd.edit(vim.fn.fnameescape(temp .. "/project/src/b.py"))
harpoon:list():add()
assert(harpoon:list():length() == 2)
vim.cmd.cd(vim.fn.fnameescape(temp .. "/project/src"))
harpoon:list():select(1)
assert(vim.api.nvim_buf_get_name(0) == temp .. "/project/src/a.py", "marks remain usable after changing cwd")
harpoon:list().items[1].value = "src/a.py"
for _, map in ipairs(vim.api.nvim_get_keymap "n") do
    if map.lhs == "<F4>" then
        map.callback()
        break
    end
end
assert(
    harpoon:list().items[1].value == temp .. "/project/src/a.py",
    "legacy relative items migrate against the project root"
)
assert(require("editor.root").get() == temp .. "/project", "Harpoon menu retains its source project")
harpoon.ui:toggle_quick_menu(harpoon:list())
vim.fn.delete(temp, "rf")
print "PASS: real Harpoon project lists, absolute marks across cwd changes, legacy item migration, and menu root context"
