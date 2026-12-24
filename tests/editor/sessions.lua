local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local scratch = vim.fn.tempname()
vim.fn.mkdir(scratch, "p")
scratch = assert(vim.uv.fs_realpath(scratch))
local script = scratch .. "/child.lua"
vim.fn.writefile(
    vim.split(
        [=[
vim.opt.rtp:prepend(assert(vim.env.SESSION_TEST_ROOT))
vim.o.hidden = true
local api = vim.api
local dir = assert(vim.env.SESSION_TEST_DIR)
local tabs = require "editor.buffers.tabs"
tabs.setup()
local sessions = require "editor.sessions"
vim.notify = function() end
vim.cmd.cd(vim.fn.fnameescape(dir))
local function open(name) vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. name)); return api.nvim_get_current_buf() end
if vim.env.SESSION_TEST_MODE == "save" then
    local a = open("a file.lua")
    vim.b[a].project_root = dir
    open("hidden.lua")
    open("a file.lua")
    vim.cmd.vsplit(vim.fn.fnameescape(dir .. "/split.lua"))
    vim.t.project_root = dir
    vim.cmd.tabnew(vim.fn.fnameescape(dir .. "/second.lua"))
    open("a file.lua")
    sessions.setup()
    local options = vim.o.sessionoptions
    assert(not sessions.save(), "headless autosave is disabled")
    assert(sessions.save({ explicit = true }))
    assert(vim.o.sessionoptions == options)
    sessions.stop()
    vim.g.workspace_session_autosave = true
    assert(not sessions.save(), "stop disables autosave")
    assert(sessions.save({ explicit = true }), "explicit save reenables autosave")
else
    sessions.setup()
    local list = sessions.list()
    assert(#list == 1)
    api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved" })
    assert(not sessions.load({ last = true }), "dirty buffers block restore")
    vim.bo.modified = false
    assert(sessions.load({ last = true }))
    local pages = api.nvim_list_tabpages()
    assert(#pages == 2 and #api.nvim_tabpage_list_wins(pages[1]) == 2)
    local first, second = tabs.list(pages[1]), tabs.list(pages[2])
    assert(#first == 3 and #second == 2, vim.inspect(tabs.snapshot()))
    assert(api.nvim_buf_get_name(first[2]) == dir .. "/hidden.lua")
    assert(first[1] == second[2], "shared buffer identity restored")
    assert(vim.t[pages[1]].project_root == dir and vim.b[first[1]].project_root == dir)
    assert(api.nvim_get_current_tabpage() == pages[2])
    vim.fn.writefile({ '{"version":1,"tabs":[]}' }, dir .. "/state/nvim/workspace-sessions/bad.json")
    assert(#sessions.list() == 1, "malformed metadata ignored")
    assert(vim.system({ "git", "init", "--quiet", dir }):wait().code == 0)
    assert(vim.system({ "git", "-C", dir, "symbolic-ref", "HEAD", "refs/heads/alternate" }):wait().code == 0)
    assert(not sessions.load(), "current-workspace restore does not cross Git branches")
    assert(sessions.load({ last = true }), "last workspace can restore across branches")
    vim.g.workspace_session_autosave = true
    assert(not sessions.save(), "cross-branch restore must pause autosave")
    assert(#sessions.list() == 1)
    assert(sessions.save({ explicit = true }))
    assert(sessions.save(), "explicit save reenables autosave on the checked-out branch")
    assert(#sessions.list() == 2)
    assert(sessions.load({ item = list[1] }))
    assert(not sessions.save(), "selecting another branch must also pause autosave")
    assert(sessions.load())
    assert(sessions.save(), "restoring the current branch reenables autosave")
end
]=],
        "\n"
    ),
    script
)
local ok, err = pcall(function()
    for _, mode in ipairs({ "save", "restore" }) do
        local result = vim.system({ vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-l", script }, {
            text = true,
            env = {
                XDG_STATE_HOME = scratch .. "/state",
                SESSION_TEST_ROOT = root,
                SESSION_TEST_DIR = scratch,
                SESSION_TEST_MODE = mode,
            },
        }):wait()
        assert(result.code == 0, result.stdout .. result.stderr)
    end
end)
vim.fn.delete(scratch, "rf")
assert(ok, err)
print "Session restore checks passed"
