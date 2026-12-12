-- Run: nvim --headless -u NONE -i NONE -l tests/features/oil-git.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local temp = vim.fn.tempname() .. " oil space"
vim.fn.mkdir(temp .. "/sub", "p")
temp = assert(vim.uv.fs_realpath(temp))
local function git(args)
    local command = { "git", "-C", temp }
    vim.list_extend(command, args)
    local result = vim.system(command, { text = true }):wait()
    assert(result.code == 0, result.stderr)
end
git({ "init", "-q" })
vim.fn.writefile({ "original" }, temp .. "/original.txt")
git({ "add", "." })
git({ "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "baseline" })
assert(vim.uv.fs_rename(temp .. "/original.txt", temp .. "/moved file.txt"))
git({ "add", "-A" })
for _, name in ipairs({ "a space.txt", 'quote"name.txt', "line\nbreak.txt", "sub/nested.txt" }) do
    vim.fn.writefile({ "new" }, temp .. "/" .. name)
end
local buf = api.nvim_create_buf(false, true)
local directory = temp
local entries = {
    { name = "moved file.txt", type = "file" },
    { name = "a space.txt", type = "file" },
    { name = 'quote"name.txt', type = "file" },
    { name = "line\nbreak.txt", type = "file" },
    { name = "sub", type = "directory" },
}
api.nvim_buf_set_lines(buf, 0, -1, false, { "rename", "space", "quote", "newline", "directory" })
package.loaded.oil = {
    get_current_dir = function()
        return directory
    end,
    get_entry_on_line = function(_, row)
        return entries[row]
    end,
}
local oil_git = require "features.oil.git"
oil_git.setup()
local callbacks = #api.nvim_get_autocmds({ group = "OilGitStatus" })
oil_git.setup()
assert(#api.nvim_get_autocmds({ group = "OilGitStatus" }) == callbacks)
local ns = api.nvim_get_namespaces().OilGitStatus
local function marks()
    return api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })
end
oil_git.refresh(buf)
assert(
    vim.wait(3000, function()
        return #marks() == 5
    end),
    "Git signs must cover literal filenames and nested changes"
)
assert(marks()[1][4].sign_text:match "R", "rename destination must receive the rename sign")

-- Resolve requests out of order and delete buffers while callbacks are queued.
local system, requests = vim.system, {}
vim.system = function(args, opts, callback)
    requests[#requests + 1] = callback
    return {}
end
oil_git.refresh(buf)
directory = temp .. "/sub"
entries = { { name = "nested.txt", type = "file" } }
api.nvim_buf_set_lines(buf, 0, -1, false, { "nested" })
oil_git.refresh(buf)
requests[1]({ code = 0, stdout = temp .. "\n" })
assert(#requests == 2, "superseded requests must stop before running git status")
requests[2]({ code = 0, stdout = temp .. "\n" })
requests[3]({ code = 0, stdout = "?? sub/nested.txt\0" })
vim.wait(10)
assert(#marks() == 1 and marks()[1][4].sign_text:match "?")
oil_git.refresh(buf)
requests[4]({ code = 0, stdout = temp .. "\n" })
requests[5]({ code = 0, stdout = "?? sub/nested.txt\0" })
api.nvim_buf_delete(buf, { force = true })
vim.wait(10)
vim.system = system
vim.fn.delete(temp, "rf")
print "PASS: Oil Git filenames/renames/directories, setup idempotence, stale responses, deleted-buffer cleanup"
