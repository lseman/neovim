-- Run: nvim --headless -u NONE -i NONE -l tests/features/explorer-drag.lua
-- Drives a real explorer in a child Neovim with real mouse input.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local snacks = vim.fn.stdpath "data" .. "/lazy/snacks.nvim"
assert(vim.fn.isdirectory(snacks) == 1, "Install snacks.nvim before running this test")
local temp = vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h")) .. "/drag-" .. vim.uv.hrtime()
local project = temp .. "/project"
local function path(name)
    return project .. "/" .. name
end
local function write(name, text)
    vim.fn.mkdir(vim.fs.dirname(path(name)), "p")
    vim.fn.writefile({ text or name }, path(name))
end
local function exists(name)
    return vim.uv.fs_lstat(path(name)) ~= nil
end
local function read(name)
    return vim.fn.readfile(path(name))[1]
end
for _, name in ipairs({ "alpha/keep.txt", "beta/clash.txt", "one.txt", "two.txt", "clash.txt", "dirty.txt" }) do
    write(name)
end
write("pkg/inner.txt", "inner")

local child = vim.fn.jobstart(
    { vim.v.progpath, "--embed", "--headless", "-u", "NONE", "-i", "NONE" },
    { rpc = true, env = { XDG_STATE_HOME = temp .. "/state", XDG_CACHE_HOME = temp .. "/cache" } }
)
assert(child > 0)
local function lua(code, ...)
    return vim.rpcrequest(child, "nvim_exec_lua", code, { ... })
end
local function eventually(condition, message)
    assert(vim.wait(5000, condition, 20), message)
end
lua(
    [[
    local root, snacks, project = ...
    vim.opt.rtp:prepend(root)
    vim.opt.rtp:prepend(snacks)
    vim.o.columns, vim.o.lines, vim.o.mouse, vim.o.hidden = 120, 40, "a", true
    -- Keep consecutive drags from counting as double clicks, which depends on timing
    -- and, before Neovim 0.13, on where the previous drag ended.
    vim.o.mousetime = 0
    _G.messages = {}
    require("snacks").setup({ picker = { enabled = true } })
    vim.notify = function(message) table.insert(messages, message) end
    require("features.explorer.drag").setup()
    vim.cmd.cd(project)
    Snacks.explorer({ cwd = project })
]],
    root,
    snacks,
    project
)

-- Screen cell of an entry in the explorer, once it is listed.
local function cell(name)
    local position
    eventually(function()
        position = lua(
            [[
            local wanted = ...
            local picker = Snacks.picker.get({ source = "explorer" })[1]
            if not picker or picker:is_active() then return end
            local list = picker.list
            for index = 1, list:count() do
                if list:get(index).file == wanted then
                    local screen = vim.fn.screenpos(list.win.win, list:idx2row(index), 1)
                    if screen.row > 0 then return { screen.row - 1, screen.col + 1 } end
                end
            end
        ]],
            name == "" and project or path(name)
        )
        return type(position) == "table"
    end, "explorer never listed " .. name)
    return position
end
local function mouse(action, position)
    vim.rpcrequest(child, "nvim_input_mouse", "left", action, "", 0, position[1], position[2])
    vim.uv.sleep(60)
end
local function drag(from, to)
    local start, finish = cell(from), cell(to)
    mouse("press", start)
    mouse("drag", finish)
    mouse("release", finish)
end
local function asking()
    return lua [[return #Snacks.picker.get({ source = "select" }) > 0]]
end
local function answer(yes)
    eventually(asking, "no confirmation appeared")
    vim.uv.sleep(150)
    vim.rpcrequest(child, "nvim_input", yes and "<Down><CR>" or "<CR>")
    eventually(function()
        return not asking()
    end, "confirmation stayed open")
end
local function refused(pattern)
    eventually(function()
        return lua(
            [[local text = ...
            return vim.iter(messages):any(function(m) return m:find(text, 1, true) ~= nil end)]],
            pattern
        )
    end, "missing refusal: " .. pattern)
    assert(not asking(), "a refused drop must not ask for confirmation")
    lua "messages = {}"
end
local function open_folder(name)
    lua(
        [[
        local tree = require "snacks.explorer.tree"
        local picker = Snacks.picker.get({ source = "explorer" })[1]
        tree:open(...)
        require("snacks.explorer.actions").update(picker, { refresh = true })
    ]],
        path(name)
    )
end

-- The default answer moves nothing.
drag("one.txt", "alpha")
answer(false)
assert(exists "one.txt" and not exists "alpha/one.txt", "declining must leave the file in place")

-- Confirming moves the file, and an open buffer follows it with its cursor and number.
local buf = lua(
    [[
    vim.cmd.wincmd "l"
    local picker = Snacks.picker.get({ source = "explorer" })[1]
    vim.api.nvim_set_current_win(picker.main)
    vim.cmd.edit(...)
    return vim.api.nvim_get_current_buf()
]],
    path "one.txt"
)
drag("one.txt", "alpha")
answer(true)
eventually(function()
    return exists "alpha/one.txt" and not exists "one.txt"
end, "the drop did not move the file")
eventually(function()
    return lua("return vim.api.nvim_buf_get_name(...)", buf) == path "alpha/one.txt"
end, "the open buffer did not follow the move")
assert(lua("local b = ...; vim.api.nvim_buf_call(b, function() vim.cmd 'silent write' end); return true", buf))
assert(read "alpha/one.txt" == "one.txt", "the moved buffer saves to its new path")

-- Dropping onto a file targets that file's folder.
open_folder "alpha"
drag("two.txt", "alpha/keep.txt")
answer(true)
eventually(function()
    return exists "alpha/two.txt"
end, "dropping onto a file did not use its folder")

-- Existing files are never replaced.
drag("clash.txt", "beta")
refused "already exists"
assert(read "clash.txt" == "clash.txt" and read "beta/clash.txt" == "beta/clash.txt")

-- Unsaved work blocks the move, including inside a dragged folder.
lua(
    [[
    local file = ...
    vim.api.nvim_set_current_win(Snacks.picker.get({ source = "explorer" })[1].main)
    vim.cmd.edit(file)
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "UNSAVED" })
]],
    path "pkg/inner.txt"
)
drag("pkg", "beta")
refused "save inner.txt first"
assert(exists "pkg/inner.txt")
-- The drag left the explorer focused, so save the edited buffer by name.
lua([[vim.api.nvim_buf_call(vim.fn.bufnr(...), function() vim.cmd "silent write" end)]], path "pkg/inner.txt")
drag("pkg", "beta")
answer(true)
eventually(function()
    return exists "beta/pkg/inner.txt" and not exists "pkg"
end, "the folder did not move")
assert(read "beta/pkg/inner.txt" == "UNSAVED")
eventually(function()
    return lua("return vim.fn.bufnr(...) ~= -1", path "beta/pkg/inner.txt")
end, "a buffer inside the moved folder did not follow it")

-- A folder cannot move into itself, and dropping where it already is does nothing.
open_folder "beta/pkg"
drag("beta", "beta/pkg")
refused "into itself"
drag("dirty.txt", "")
vim.uv.sleep(200)
assert(not asking() and exists "dirty.txt", "dropping in the same folder must be silent")

-- A selection moves together when one of its entries is dragged.
write "three.txt"
write "four.txt"
lua [[
    local picker = Snacks.picker.get({ source = "explorer" })[1]
    require("snacks.explorer.tree"):refresh(picker:cwd())
    require("snacks.explorer.actions").update(picker, { refresh = true })
]]
cell "three.txt"
cell "four.txt"
lua(
    [[
    local wanted = { [select(1, ...)] = true, [select(2, ...)] = true }
    local list = Snacks.picker.get({ source = "explorer" })[1].list
    local items = {}
    for index = 1, list:count() do
        if wanted[list:get(index).file] then items[#items + 1] = list:get(index) end
    end
    list:set_selected(items)
]],
    path "three.txt",
    path "four.txt"
)
drag("three.txt", "alpha")
answer(true)
eventually(function()
    return exists "alpha/three.txt" and exists "alpha/four.txt"
end, "the selection did not move together")

-- A plain click still just moves the cursor, and the root cannot be dragged.
local target = cell "dirty.txt"
mouse("press", target)
mouse("release", target)
eventually(function()
    return lua [[return Snacks.picker.get({ source = "explorer" })[1]:current().file]] == path "dirty.txt"
end, "clicking no longer selects an entry")
drag("", "alpha")
vim.uv.sleep(200)
assert(not asking() and exists "dirty.txt")
assert(lua "return vim.api.nvim_get_mode().mode" == "n", "dragging must not leave a visual selection")

-- Dragging right after clicking the same entry arrives as a double-click drag.
lua "vim.o.mousetime = 5000"
local again = cell "dirty.txt"
mouse("press", again)
mouse("release", again)
drag("dirty.txt", "alpha")
answer(false)
assert(exists "dirty.txt")
assert(#lua "return messages" == 0, vim.inspect(lua "return messages"))

vim.fn.jobstop(child)
vim.fn.delete(temp, "rf")
print "PASS: explorer drag moves with confirmation, refuses overwrite/unsaved/self moves, and keeps buffers"
