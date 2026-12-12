local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.o.hidden = true
local api = vim.api
local project = require "editor.root"
local temp = vim.fn.tempname() .. " roots with spaces"
vim.fn.mkdir(temp, "p")
temp = assert(vim.uv.fs_realpath(temp))
for _, path in ipairs({ "/repo/.git", "/repo/pkg/src", "/other", "/repo-other", "/manual" }) do
    vim.fn.mkdir(temp .. path, "p")
end
vim.fn.writefile({ "{}" }, temp .. "/repo/pkg/package.json")
vim.cmd.cd(vim.fn.fnameescape(temp .. "/other"))
vim.cmd.edit(vim.fn.fnameescape(temp .. "/repo/pkg/src/new.ts"))
local buf = api.nvim_get_current_buf()
assert(project.get() == temp .. "/repo/pkg", "nested package markers win over the outer repository")
local get_clients = vim.lsp.get_clients
local clients = {}
vim.lsp.get_clients = function()
    return clients
end
assert(project.get(temp .. "/repo/pkg") == temp .. "/repo/pkg", "directory markers are searched inside the directory")
assert(project.get(temp .. "/other") == temp .. "/other", "an unmarked directory resolves to itself")
assert(project.get(temp .. "/alias-missing") == temp, "a nonexistent filename still resolves from its parent")
assert(project.get "git+custom://remote/path" == temp .. "/other", "URI buffers are not treated as local paths")
clients = { { name = "typescript", root_dir = temp .. "/repo" } }
assert(project.get() == temp .. "/repo/pkg", "a broad LSP root must not hide a more specific project")
clients[1].workspace_folders = { { uri = vim.uri_from_fname(temp .. "/repo/pkg/src") } }
assert(project.get() == temp .. "/repo/pkg/src")
clients =
    { { name = "copilot", root_dir = temp .. "/repo/pkg/src" }, { name = "wrong", root_dir = temp .. "/repo-other" } }
assert(project.get() == temp .. "/repo/pkg", "ignore AI clients and sibling path prefixes")
clients = { { name = "wrong", root_dir = temp .. "/repo" } }
api.nvim_buf_set_name(buf, temp .. "/repo-other/file.ts")
assert(project.get() == temp .. "/repo-other", "a sibling whose name shares the root prefix is not inside that root")
api.nvim_buf_set_name(buf, temp .. "/repo/pkg/src/new.ts")
clients = {}
project.setup()
api.nvim_cmd({ cmd = "ProjectRoot", args = { temp .. "/manual" } }, {})
assert(project.get() == temp .. "/manual")
vim.cmd("ProjectRoot " .. vim.fn.fnameescape(temp .. "/manual"))
assert(project.get() == temp .. "/manual")
vim.b.project_root = temp .. "/other"
assert(project.get() == temp .. "/other", "buffer overrides take priority over tab overrides")
vim.b.project_root = nil
vim.cmd "tabnew"
assert(project.get() == temp .. "/other", "tab overrides do not leak into new tabs")
vim.cmd "tabclose"
vim.cmd "ProjectRoot!"
assert(project.get() == temp .. "/repo/pkg")
assert(vim.fn.getcwd() == temp .. "/other", "root selection never changes cwd")
assert(vim.uv.fs_symlink(temp .. "/repo", temp .. "/alias", { dir = true }))
assert(
    project.get(temp .. "/alias/pkg/src/nonexistent/deep/file.ts") == temp .. "/repo/pkg",
    "new files through symlinks resolve to the real project"
)
local captured = {}
Snacks = {
    picker = {
        files = function(opts)
            captured.files = opts.cwd
        end,
        grep = function(opts)
            captured.grep = opts.cwd
        end,
    },
    terminal = {
        toggle = function(_, opts)
            captured.terminal = opts.cwd
        end,
    },
}
local spec = require "plugins.ui.snacks"
for _, key in ipairs(spec.keys) do
    if key[1] == "<leader>ff" or key[1] == "<leader>sg" or key[1] == "<leader>Tt" then
        key[2]()
    end
end
assert(captured.files == project.get() and captured.grep == project.get() and captured.terminal == project.get())
for _, key in ipairs(spec.keys) do
    if key[1] == "<leader>fF" or key[1] == "<leader>sG" or key[1] == "<leader>TT" then
        key[2]()
    end
end
assert(captured.files == vim.fn.getcwd() and captured.grep == vim.fn.getcwd() and captured.terminal == vim.fn.getcwd())
local configured
package.loaded.harpoon = {
    setup = function(_, opts)
        configured = opts
    end,
}
require("plugins.navigation.harpoon").config()
assert(configured.settings.key() == project.get())
assert(
    configured.default.create_list_item({}).value == api.nvim_buf_get_name(buf),
    "Harpoon stores absolute paths independent of cwd"
)
assert(require("features.python.context").resolve(buf).root == project.get(buf))
local terminal = api.nvim_create_buf(false, true)
vim.b[terminal].snacks_terminal = { cwd = temp .. "/repo/pkg" }
assert(project.get(terminal) == temp .. "/repo/pkg", "generic terminals retain the directory they were opened in")
vim.lsp.get_clients = get_clients
vim.fn.delete(temp, "rf")
print "PASS: nested roots, LSP workspaces, ignored clients, overrides, tabs, symlinks/new files, cwd/project shortcuts, Harpoon, and Python agreement"
