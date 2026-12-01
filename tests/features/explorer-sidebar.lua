-- Run: nvim --headless -u NONE -i NONE -l tests/features/explorer-sidebar.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local snacks = vim.fn.stdpath "data" .. "/lazy/snacks.nvim"
assert(vim.fn.isdirectory(snacks) == 1, "Install snacks.nvim before running this test")
local temp = vim.fn.tempname()
vim.fn.mkdir(temp .. "/project/.git", "p")
vim.fn.writefile({ "one" }, temp .. "/project/one.txt")
vim.fn.writefile({ "message" }, temp .. "/project/.git/COMMIT_EDITMSG")

local function start(arguments)
    local command = { vim.v.progpath, "--embed", "--headless", "-u", "NONE", "-i", "NONE" }
    vim.list_extend(command, arguments or {})
    local child = vim.fn.jobstart(command, { rpc = true })
    assert(child > 0)
    local function lua(code, ...)
        return vim.rpcrequest(child, "nvim_exec_lua", code, { ... })
    end
    lua(
        [[
        local root, snacks = ...
        vim.opt.rtp:prepend(root)
        vim.opt.rtp:prepend(snacks)
        vim.o.columns, vim.o.lines = 120, 40
        vim.cmd "filetype on"
        require("snacks").setup({ picker = { enabled = true } })
        _G.startup = require "features.explorer.sidebar"
        startup.setup()
    ]],
        root,
        snacks
    )
    return child, lua
end

-- Starts are classified as a folder workspace, a file edit, or a borrowed editor.
local function kind(arguments, setup, from_stdin)
    local child, lua = start(arguments)
    if setup then
        lua(setup)
    end
    local result = lua([[return require("features.startup").kind(...)]], from_stdin or false)
    vim.fn.jobstop(child)
    return result
end
assert(kind() == "workspace", "a start without arguments")
assert(kind({ vim.fn.fnamemodify(temp, ":h") }) == "workspace", "a directory, even a temporary one")
assert(kind({ root .. "/init.lua" }) == "files", "an ordinary file")
assert(kind(nil, "vim.v.this_session = '/some/Session.vim'") == "files", "an explicit session script")
assert(kind(nil, nil, true) == "borrowed", "piped input")
assert(kind({ temp .. "/project/one.txt" }) == "borrowed", "a temporary file borrowed by another program")
assert(kind({ temp .. "/project/.git/COMMIT_EDITMSG" }) == "borrowed", "git messages")
assert(kind({ "-d", root .. "/init.lua", root .. "/stylua.toml" }) == "borrowed", "diff mode")
assert(kind(nil, "vim.bo.filetype = 'man'") == "borrowed", "the man pager")

local function explorer_session()
    local child, lua = start()
    lua(
        [[
        local project = ...
        vim.cmd.edit(project .. "/one.txt")
        startup.open(project)
    ]],
        temp .. "/project"
    )
    local function count()
        return lua [[return #Snacks.picker.get({ source = "explorer" })]]
    end
    local function settled(expected)
        vim.uv.sleep(200)
        return vim.wait(3000, function()
            return count() == expected
        end, 20)
    end
    assert(settled(1))
    assert(lua "return vim.bo.filetype" ~= "snacks_picker_list", "opening must not take focus")
    return child, lua, settled
end
local function exits(child, command)
    vim.rpcnotify(child, "nvim_command", command)
    return vim.fn.jobwait({ child }, 5000)[1] == 0
end

-- Quitting the last editing window leaves Neovim.
for _, command in ipairs({ "quit", "wq", "xit" }) do
    local child = explorer_session()
    assert(exits(child, command), command .. " must exit despite the sidebar")
end

local slow, run = explorer_session()
run [[vim.api.nvim_create_autocmd("BufWritePre", { callback = function() vim.wait(300) end })]]
assert(exits(slow, "wq"), "wq must exit when saving waits on a formatter")

-- Another editing window keeps both the editor and the sidebar.
local child, lua, settled = explorer_session()
lua "vim.cmd.vsplit(); vim.cmd.quit()"
assert(settled(1), "closing one of two windows keeps the sidebar")

-- A refused quit brings the sidebar back.
lua [[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved" })
    assert(not pcall(vim.cmd.quit))
]]
assert(settled(1), "the sidebar returns when unsaved changes stop the quit")

-- Session restore uses saved visibility, never the outgoing workspace's tree.
lua [[
    _G.saved_explorer = require("features.explorer.session").snapshot(vim.fn.getcwd())
    vim.api.nvim_exec_autocmds("User", { pattern = "WorkspaceLoadPre" })
]]
assert(settled(0))
lua [[
    vim.cmd "silent! only!"
    vim.api.nvim_exec_autocmds("User", {
        pattern = "WorkspaceLoadPost",
        data = { state = { explorer = _G.saved_explorer } },
    })
]]
assert(settled(1), "a saved open sidebar returns")
lua [[
    vim.api.nvim_exec_autocmds("User", { pattern = "WorkspaceLoadPre" })
    vim.api.nvim_exec_autocmds("User", {
        pattern = "WorkspaceLoadPost",
        data = { state = { explorer = { sidebars = {}, expanded = {} } } },
    })
]]
assert(settled(0), "a saved closed sidebar stays closed")
lua [[
    startup.open()
    assert(vim.wait(1000, function() return #Snacks.picker.get({ source = "explorer" }) == 1 end))
    vim.api.nvim_exec_autocmds("User", { pattern = "WorkspaceLoadPre" })
    vim.api.nvim_exec_autocmds("User", { pattern = "WorkspaceLoadPost" })
]]
assert(settled(0), "sessions without saved tree state default to closed")
lua "vim.bo.modified = false"
assert(exits(child, "quit"))

-- Ctrl-Q quits from the tree and its search box instead of filling the quickfix list.
for _, window in ipairs({ "list", "input" }) do
    child, lua, settled = explorer_session()
    lua(
        [[
        local window = ...
        Snacks.picker.get({ source = "explorer" })[1]:close()
        assert(vim.wait(1000, function() return #Snacks.picker.get({ source = "explorer" }) == 0 end))
        local options = require("config.snacks.picker").sources.explorer
        Snacks.explorer(vim.tbl_deep_extend("force", { cwd = vim.fn.getcwd() }, options))
    ]],
        window
    )
    assert(settled(1))
    lua(
        [[
        local picker = Snacks.picker.get({ source = "explorer" })[1]
        picker:focus(...)
    ]],
        window
    )
    vim.uv.sleep(200)
    assert(lua "return vim.bo.filetype" == "snacks_picker_" .. window, "focus did not reach the " .. window)
    vim.rpcnotify(child, "nvim_input", "<C-q>")
    assert(vim.fn.jobwait({ child }, 5000)[1] == 0, "Ctrl-Q must quit from the explorer " .. window)
end

vim.fn.delete(temp, "rf")
print "PASS: startup classification, quitting from the last window, refused quits, session restore, and Ctrl-Q"
