-- Drag files and directories onto a directory in the Snacks explorer.
-- Keys are observed globally: mouse mappings follow the focused buffer, so they
-- would miss a drag that starts while another window has focus.
local M = {}
local api = vim.api
local ns = api.nvim_create_namespace "ConfigExplorerDrag"
local drag

-- A press soon after another on the same cell arrives, with its drag and release,
-- as a double or later click.
local events = {}
for _, clicks in ipairs({ "", "2-", "3-", "4-" }) do
    events[vim.keycode("<" .. clicks .. "LeftMouse>")] = "press"
    events[vim.keycode("<" .. clicks .. "LeftDrag>")] = "motion"
    events[vim.keycode("<" .. clicks .. "LeftRelease>")] = "release"
end

-- The explorer and entry under the mouse, if it is over an explorer list.
local function under_mouse()
    local mouse = vim.fn.getmousepos()
    if mouse.winid == 0 or mouse.line < 1 or mouse.column < 1 then
        return
    end
    if vim.bo[api.nvim_win_get_buf(mouse.winid)].filetype ~= "snacks_picker_list" then
        return
    end
    for _, picker in ipairs(Snacks.picker.get({ source = "explorer" })) do
        local list = picker.list
        if list.win.win == mouse.winid then
            local index = list:row2idx(mouse.line)
            return picker, index >= 1 and index <= list:count() and list:get(index) or nil
        end
    end
end

local function destination()
    local picker, item = under_mouse()
    if picker == drag.picker and item then
        return item.dir and item.file or vim.fs.dirname(item.file)
    end
end

-- The dragged entry, or the whole selection when it is part of one.
local function sources(picker, item)
    local selected = vim.tbl_map(function(entry)
        return entry.file
    end, picker:selected())
    return vim.tbl_contains(selected, item.file) and selected or { item.file }
end

local function describe(paths)
    return #paths == 1 and vim.fs.basename(paths[1]) or (#paths .. " items")
end

local function clear(state)
    if api.nvim_buf_is_valid(state.picker.list.win.buf or -1) then
        api.nvim_buf_clear_namespace(state.picker.list.win.buf, ns, 0, -1)
    end
    api.nvim_echo({ { "" } }, false, {})
end

-- Highlight the destination and say what releasing the button would do.
local function preview(state, target)
    clear(state)
    local list = state.picker.list
    for index = list.top, math.min(list:count(), list.top + list:height() - 1) do
        if target and list:get(index).file == target then
            local row = list:idx2row(index) - 1
            api.nvim_buf_set_extmark(list.win.buf, ns, row, 0, {
                end_row = row + 1,
                end_col = 0,
                hl_group = "CurSearch", -- Stands apart from the cursor line.
                hl_eol = true,
                priority = 10000,
                strict = false,
            })
        end
    end
    local text = target and ("Move %s to %s/"):format(describe(state.paths), vim.fn.fnamemodify(target, ":~:."))
        or "Release to cancel"
    api.nvim_echo({ { text } }, false, {})
    vim.cmd.redraw()
end

local function drop(picker, paths, target)
    local move = require "features.explorer.move"
    local function refuse(reason)
        vim.notify("Not moved: " .. reason, vim.log.levels.WARN)
    end
    local moves, reason = move.plan(paths, target)
    if not moves then
        return refuse(reason)
    end
    if #moves == 0 then
        return
    end
    local prompt = ("Move %s to %s/?"):format(describe(paths), vim.fn.fnamemodify(target, ":~:."))
    Snacks.picker.util.confirm(prompt, function()
        -- Files and buffers may have changed while the question was open.
        moves, reason = move.plan(paths, target)
        if not moves then
            return refuse(reason)
        end
        local tree = require "snacks.explorer.tree"
        local last
        for _, step in ipairs(moves) do
            local ok, err = move.move(step.from, step.to)
            tree:refresh(vim.fs.dirname(step.from))
            if not ok then
                refuse(vim.fs.basename(step.from) .. ": " .. tostring(err))
                break
            end
            last = step.to
        end
        tree:refresh(target)
        if not picker.closed then
            tree:open(target)
            picker.list:set_selected()
            require("snacks.explorer.actions").update(picker, { target = last or target })
        end
    end)
end

-- Returning "" consumes the key, which keeps a drag from starting a selection.
local function on_key(event)
    if event == "press" then
        drag = nil
        local picker, item = under_mouse()
        if picker then
            -- The explorer's root directory and blank rows have nothing to move.
            local movable = item and item.file ~= picker:cwd()
            drag = { picker = picker, item = movable and item or nil }
        end
    elseif drag and event == "motion" then
        local state = drag
        if state.item then
            local target = destination()
            state.paths = state.paths or sources(state.picker, state.item)
            vim.schedule(function()
                if drag == state then
                    preview(state, target)
                end
            end)
        end
        state.moved = true
        return ""
    elseif drag and event == "release" then
        local state = drag
        local target = state.paths and destination()
        drag = nil
        if state.paths then
            vim.schedule(function()
                clear(state)
                if target then
                    drop(state.picker, state.paths, target)
                end
            end)
        end
        if state.moved then
            return ""
        end
    end
end

function M.setup()
    vim.on_key(function(key, typed)
        local event = events[typed and typed ~= "" and typed or key]
        if not event then
            return
        end
        -- Neovim removes a failing key listener, so report errors instead.
        local ok, result = pcall(on_key, event)
        if not ok then
            drag = nil
            vim.schedule(function()
                vim.notify("Explorer drag failed: " .. tostring(result), vim.log.levels.ERROR)
            end)
            return
        end
        return result
    end, ns)
end

return M
