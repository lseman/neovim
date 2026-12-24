-- Run: nvim --headless -u NONE -i NONE -l tests/features/workspace-restore.lua
-- Quits and restarts a real Neovim with an attached UI and checks what comes back.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local snacks = vim.fn.stdpath "data" .. "/lazy/snacks.nvim"
assert(vim.fn.isdirectory(snacks) == 1, "Install snacks.nvim before running this test")
local temp = vim.fn.tempname()
vim.fn.mkdir(temp, "p")
temp = vim.uv.fs_realpath(temp)
local project, state = temp .. "/project", temp .. "/state"
for _, name in ipairs({ "src/deep/inner.txt", "src/main.txt", "docs/guide.txt", "docs/more/a.txt", "top.txt" }) do
    vim.fn.mkdir(vim.fs.dirname(project .. "/" .. name), "p")
    vim.fn.writefile({ name, "second", "third" }, project .. "/" .. name)
end
vim.fn.mkdir(project .. "/.git", "p")
vim.fn.writefile({ "message" }, project .. "/.git/COMMIT_EDITMSG")
local oil = vim.fn.stdpath "data" .. "/lazy/oil.nvim"
assert(vim.fn.isdirectory(oil) == 1, "Install oil.nvim before running this test")
vim.fn.writefile(
    vim.split(
        ([[
vim.g.loaded_netrwPlugin = 1
vim.opt.rtp:prepend(%q)
vim.opt.rtp:prepend(%q)
vim.opt.rtp:prepend(%q)
require("oil").setup() -- Renames folder arguments to oil:// before VimEnter.
vim.o.hidden = true
vim.o.showtabline = 2 -- Keep the editor height constant as tabs come and go.
vim.cmd "filetype on"
require("snacks").setup({ picker = { enabled = true } })
require("editor.buffers.tabs").setup()
require("editor.sessions").setup()
require("features.explorer.sidebar").setup()
require("features.startup").setup()
]]):format(root, snacks, oil),
        "\n"
    ),
    temp .. "/init.lua"
)

local child
local function lua(code, ...)
    return vim.rpcrequest(child, "nvim_exec_lua", code, { ... })
end
local function eventually(condition, message)
    assert(vim.wait(5000, condition, 30), message)
end
local function explorers()
    return lua [[return #Snacks.picker.get({ source = "explorer" })]]
end
local function start(options)
    options = options or {}
    local command = { vim.v.progpath, "--embed", "-u", temp .. "/init.lua", "-i", "NONE" }
    vim.list_extend(command, options.args or {})
    child = vim.fn.jobstart(command, { rpc = true, cwd = options.cwd or project, env = { XDG_STATE_HOME = state } })
    assert(child > 0)
    vim.rpcrequest(child, "nvim_ui_attach", 120, 40, {})
    eventually(function()
        return lua "return vim.v.vim_did_enter" == 1
    end, "startup did not finish")
    vim.uv.sleep(500)
end
local function quit(command)
    vim.rpcnotify(child, "nvim_command", command or "qa")
    assert(vim.fn.jobwait({ child }, 5000)[1] == 0, "the editor did not exit")
end
local function saved()
    local files = vim.fn.globpath(state, "**/workspace-sessions/*.json", false, true)
    assert(#files <= 1, vim.inspect(files))
    return files[1] and table.concat(vim.fn.readfile(files[1]), "\n")
end
local function layout()
    return lua [[
        local tabs, result = require "editor.buffers.tabs", {}
        for index, tab in ipairs(vim.api.nvim_list_tabpages()) do
            result[index] = vim.tbl_map(function(buf)
                return vim.fs.basename(vim.api.nvim_buf_get_name(buf))
            end, tabs.list(tab))
        end
        return result
    ]]
end
local function expanded()
    return lua(
        [[
        local tree, project = require "snacks.explorer.tree", ...
        return vim.tbl_map(function(name)
            return tree:find(project .. "/" .. name).open == true
        end, { "src", "src/deep", "docs", "docs/more" })
    ]],
        project
    )
end

-- A first start has no saved visibility: keep the tree closed until opened manually.
start()
assert(explorers() == 0, "a new workspace must not open the sidebar")
lua [[require("features.explorer.sidebar").open()]]
eventually(function()
    return explorers() == 1
end, "the sidebar opens manually")
lua(
    [[
    local project = ...
    local tree = require "snacks.explorer.tree"
    tree:open(project .. "/src/deep")
    -- A nested folder inside a collapsed one stays collapsed with its parent.
    tree:open(project .. "/docs/more")
    tree:close(project .. "/docs")
    vim.cmd.edit(project .. "/src/main.txt")
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    vim.cmd.vsplit(project .. "/top.txt")
    vim.cmd.tabnew(project .. "/src/deep/inner.txt")
    vim.cmd.tabfirst()
]],
    project
)
quit()
assert(saved(), "exiting saves the folder's session")

-- Restarting in the folder brings back tabs, windows, cursor, sidebar, and folders.
start()
eventually(function()
    return explorers() == 1
end, "the saved sidebar reopens")
assert(vim.deep_equal(layout(), { { "main.txt", "top.txt" }, { "inner.txt" } }), vim.inspect(layout()))
assert(
    lua "return #vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].buftype == '' and vim.api.nvim_win_get_config(w).relative == '' end, vim.api.nvim_tabpage_list_wins(0))"
        == 2
)
assert(lua [[
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
            local buf = vim.api.nvim_win_get_buf(win)
            if vim.api.nvim_buf_get_name(buf):match "main%.txt$" then return vim.api.nvim_win_get_cursor(win)[1] end
        end
    ]] == 3, "the cursor line is restored")
assert(vim.deep_equal(expanded(), { true, true, false, false }), vim.inspect(expanded()))
assert(lua "return vim.bo.filetype" ~= "snacks_picker_list", "restoring leaves focus on a file")
-- Close the sidebar: that choice is remembered, and so are the expanded folders.
lua [[Snacks.picker.get({ source = "explorer" })[1]:close()]]
eventually(function()
    return explorers() == 0
end, "close failed")
quit()
start()
vim.uv.sleep(500)
assert(explorers() == 0, "a closed sidebar stays closed")
assert(vim.deep_equal(expanded(), { true, true, false, false }), vim.inspect(expanded()))

-- Quitting the last window records the sidebar as open although it closes first.
lua [[vim.cmd "tabonly | only"; require("features.explorer.sidebar").open()]]
eventually(function()
    return explorers() == 1
end, "reopen failed")
quit "quit"
start()
eventually(function()
    return explorers() == 1
end, "quitting from the last window must keep the sidebar open next time")

-- Each tab remembers its own sidebar; other tabs get theirs when visited.
lua(
    [[
    vim.cmd.tabnew(... .. "/docs/guide.txt")
    require("features.explorer.sidebar").open(...)
]],
    project
)
eventually(function()
    return explorers() == 1
end, "second sidebar failed")
vim.uv.sleep(300)
quit()
start()
eventually(function()
    return explorers() == 1
end, "current tab's sidebar")
lua "vim.cmd.tabfirst()"
vim.uv.sleep(500)
assert(explorers() == 1, "the first tab's sidebar returns when visited")
quit()

-- Uneven splits beside the sidebar, and its width, survive restarts. Tabs that are
-- not visited before quitting keep theirs too.
local function sizes()
    return lua [[
        local result = {}
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
            local buf = vim.api.nvim_win_get_buf(win)
            if vim.api.nvim_win_get_config(win).relative == "" then
                local name = vim.bo[buf].buftype == "" and vim.fs.basename(vim.api.nvim_buf_get_name(buf)) or "sidebar"
                result[name] = { vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win) }
            end
        end
        return result
    ]]
end
local function settle()
    eventually(function()
        return explorers() == 1
    end, "the sidebar did not return")
    vim.uv.sleep(600)
end
local function arrange(narrow, short, sidebar_width)
    lua(
        [[
        local project, narrow, short, sidebar_width = ...
        require("features.explorer.sidebar").open(project)
        assert(vim.wait(3000, function()
            local picker = Snacks.picker.get({ source = "explorer" })[1]
            return picker ~= nil and picker.layout.root.win ~= nil and vim.api.nvim_win_is_valid(picker.layout.root.win)
        end))
        vim.wait(300)
        vim.cmd.edit(project .. "/src/main.txt")
        local first = vim.api.nvim_get_current_win()
        vim.cmd("rightbelow vsplit " .. project .. "/top.txt")
        vim.cmd("rightbelow split " .. project .. "/docs/guide.txt")
        vim.api.nvim_win_set_width(Snacks.picker.get({ source = "explorer" })[1].layout.root.win, sidebar_width)
        vim.wait(300)
        vim.api.nvim_win_set_width(first, narrow)
        vim.api.nvim_win_set_height(0, short)
    ]],
        project,
        narrow,
        short,
        sidebar_width
    )
    vim.uv.sleep(500)
end
start()
settle()
lua [[vim.cmd "silent! tabonly | silent! only"]]
vim.uv.sleep(300)
arrange(21, 8, 30)
local first_tab = sizes()
assert(
    first_tab.sidebar[1] == 30 and first_tab["main.txt"][1] == 21 and first_tab["guide.txt"][2] == 8,
    vim.inspect(first_tab)
)
lua "vim.cmd.tabnew()"
arrange(55, 25, 36)
local second_tab = sizes()
lua "vim.cmd.tabfirst()"
vim.uv.sleep(300)
quit()
start()
settle()
assert(vim.deep_equal(sizes(), first_tab), vim.inspect({ saved = first_tab, restored = sizes() }))
quit() -- without visiting the second tab
start()
settle()
lua "vim.cmd.tabnext()"
vim.uv.sleep(800)
assert(vim.deep_equal(sizes(), second_tab), vim.inspect({ saved = second_tab, restored = sizes() }))
lua "vim.cmd.tabfirst()"
quit()

-- Editing a file, writing a commit message, or opting out leaves the session alone.
local before = saved()
for _, options in ipairs({
    { args = { root .. "/stylua.toml" } },
    { args = { project .. "/.git/COMMIT_EDITMSG" } },
}) do
    start(options)
    assert(explorers() == 0, "file and borrowed starts must not open the sidebar")
    assert(#layout() == 1 and #layout()[1] == 1, vim.inspect(layout()))
    quit()
    assert(saved() == before, "only folder starts may overwrite the session")
end
start({ args = { "--cmd", "let g:workspace_session_autorestore = v:false" } })
assert(explorers() == 0, "disabling session restore must not open the sidebar")
assert(#layout() == 1, "automatic restore can be disabled")
vim.fn.jobstop(child)

-- Naming the folder restores it from anywhere.
start({ cwd = temp, args = { project } })
assert(#layout() == 2, vim.inspect(layout()))
assert(lua "return vim.fn.getcwd()" == project)
-- Oil loads folder listings asynchronously; it must not finish on a restored file.
vim.uv.sleep(500)
local kinds = lua [[
    return vim.tbl_map(function(buf)
        return vim.fs.basename(vim.api.nvim_buf_get_name(buf)) .. ":" .. vim.bo[buf].filetype
    end, vim.tbl_filter(function(buf)
        return vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" or vim.bo[buf].filetype == "oil"
    end, vim.api.nvim_list_bufs()))
]]
for _, entry in ipairs(kinds) do
    assert(not entry:match ":oil$", "restored buffers must keep their own filetype: " .. vim.inspect(kinds))
end
quit()

vim.fn.delete(temp, "rf")
print "PASS: automatic folder restore of tabs, cursor, sidebar, split sizes and expanded folders, without clobbering sessions"
