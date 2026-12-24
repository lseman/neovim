local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local scratch = vim.fn.tempname()
vim.fn.mkdir(scratch, "p")
local child = scratch .. "/child.lua"
vim.fn.writefile(
    vim.split(
        [=[
vim.opt.rtp:prepend(assert(vim.env.SESSION_TEST_ROOT))
local dir = assert(vim.env.SESSION_TEST_DIR)
local mode = assert(vim.env.SESSION_TEST_MODE)
local api = vim.api
vim.notify = function(message) io.stderr:write(message .. "\n") end
vim.cmd.cd(vim.fn.fnameescape(dir))
require("editor.buffers.tabs").setup()
local sessions = require "editor.sessions"
if mode == "a" or mode == "b" then
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. mode .. ".lua"))
    vim.t.project_root = dir
    sessions.setup()
    local command = api.nvim_cmd
    api.nvim_cmd = function(opts, ...)
        local result = command(opts, ...)
        if opts.cmd == "mksession" then
            vim.fn.writefile({}, dir .. "/ready-" .. mode)
            assert(vim.wait(5000, function()
                return vim.fn.filereadable(dir .. "/ready-a") == 1 and vim.fn.filereadable(dir .. "/ready-b") == 1
            end, 10), "both writers must stage their native session before publishing")
        end
        return result
    end
    assert(sessions.save({ explicit = true }), "concurrent writer must succeed")
else
    sessions.setup()
    local list = sessions.list()
    assert(#list == 1, "one published snapshot per project/branch")
    local saved = list[1]
    assert(saved.metadata.version == 2)
    local expected = saved.metadata.tabs[1].buffers[1]
    assert(sessions.load({ last = true }))
    assert(api.nvim_buf_get_name(0) == expected, "native layout and metadata come from the same writer")
    assert(vim.t.project_root == dir)
    local mkdir, raced = vim.fn.mkdir, false
    vim.fn.mkdir = function(...)
        if not raced then
            raced = true
            error "E739: Cannot create directory: file already exists"
        end
        return mkdir(...)
    end
    assert(sessions.save({ explicit = true }) and raced, "losing a directory creation race must not fail a save")
    vim.fn.mkdir = mkdir
    local published = vim.fn.readfile(saved.file)
    local rename = vim.uv.fs_rename
    vim.uv.fs_rename = function() return nil, "injected publish failure" end
    assert(not sessions.save({ explicit = true }))
    vim.uv.fs_rename = rename
    assert(vim.deep_equal(published, vim.fn.readfile(saved.file)), "failed saves leave the published bundle untouched")
    local directory = vim.fs.dirname(saved.file)
    assert(#vim.fn.globpath(directory, "*.tmp", false, true) == 0)
    assert(#vim.fn.globpath(directory, "*.vim", false, true) == 0, "native staging files are cleaned up")
    -- Existing version-one sidecar sessions remain readable.
    local legacy = saved.file:gsub("%.json$", ".vim")
    vim.fn.writefile(saved.metadata.session, legacy)
    saved.metadata.session, saved.metadata.version = nil, 1
    vim.fn.writefile({ vim.json.encode(saved.metadata) }, saved.file)
    assert(sessions.list()[1].file == legacy)
    assert(sessions.load({ last = true }))
    assert(api.nvim_buf_get_name(0) == expected)
end
]=],
        "\n"
    ),
    child
)
local processes = {}
local function start(mode)
    local process = vim.system({ vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-l", child }, {
        text = true,
        env = {
            XDG_STATE_HOME = scratch .. "/state",
            SESSION_TEST_ROOT = root,
            SESSION_TEST_DIR = scratch,
            SESSION_TEST_MODE = mode,
        },
    })
    processes[#processes + 1] = process
    return process
end
local ok, err = pcall(function()
    local a, b = start "a", start "b"
    for _, process in ipairs({ a, b }) do
        local result = process:wait(10000)
        assert(result.code == 0, result.stdout .. result.stderr)
    end
    local result = start("restore"):wait(10000)
    assert(result.code == 0, result.stdout .. result.stderr)
end)
for _, process in ipairs(processes) do
    if not process:is_closing() then
        process:kill(9)
    end
end
vim.fn.delete(scratch, "rf")
assert(ok, err)
print "PASS: simultaneous session writers, atomic publication, failed-save preservation, legacy restore, and staging cleanup"
