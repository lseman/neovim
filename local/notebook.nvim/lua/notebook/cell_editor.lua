-- Cell editor buffers, structural cell edits, undo, and the action picker.
local M = {}
local api = vim.api
local cells = require "notebook.cells"
local document = require "notebook.document"
local editing = require "notebook.editing"
local session = require "notebook.session"
local status = require "notebook.status"
local sessions = session.sessions
local notify = session.notify
local current = session.current
local selected = session.selected
local refresh = session.refresh
local close_inspectors = session.close_inspectors
local idle_edit = session.idle_edit
local focus = session.focus
local attach_keys = require("notebook.keys").attach

local function synchronize(state, before, changed)
    close_inspectors(state)
    editing.sync(state, before, changed)
    state.generation = state.generation + 1
    local first
    for cell, previous in pairs(changed or {}) do
        local index = cells.index(state.doc, cell)
        if index and (cell.cell_type == "code" or previous.cell_type == "code") then
            first = math.min(first or index, index)
        end
    end
    if first then
        status.changed(state, first)
    end
    if state.recovery then
        state.recovery:changed()
    end
end

local function commit_editor(state, buf)
    local cell = assert(state.editor_cells[buf], "This cell editor is no longer attached")
    local index = assert(cells.index(state.doc, cell), "Cell was removed from the notebook")
    local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    local _, before, changed = cells.apply(state.history, "source", index, { source = text })
    vim.bo[buf].modified = false
    if before then
        synchronize(state, before, changed)
    end
    refresh(state)
end

function M.cell_action(operation, args)
    local state = current()
    idle_edit(state)
    local index = selected(state) or 1
    if operation == "split" and not args then
        assert(
            api.nvim_get_current_buf() == state.buf or editing.cell(state, api.nvim_get_current_buf()),
            "Move to the cell source before splitting"
        )
        local line, col = editing.source_position(state, index)
        args = { line = line, col = col }
    end
    local at, before, changed = cells.apply(state.history, operation, index, args)
    if not at then
        return
    end
    synchronize(state, before, changed)
    refresh(state)
    focus(state, at)
    return at
end

local function history_travel(direction)
    local state = current()
    idle_edit(state)
    local index, before, changed = cells[direction](state.history)
    synchronize(state, before, changed)
    refresh(state)
    focus(state, index)
end

function M.undo()
    history_travel "undo"
end
function M.redo()
    history_travel "redo"
end

function M.apply_edits()
    local state = current()
    for _, buf in ipairs(vim.tbl_values(state.edits)) do
        if api.nvim_buf_is_valid(buf) and vim.bo[buf].modified then
            commit_editor(state, buf)
        end
    end
    notify "Cell edits applied; :NotebookSave writes the notebook file"
end

function M.actions(group)
    local state = current()
    local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
    local cursor, index = api.nvim_win_get_cursor(win), selected(state)
    local offset = index and buf == state.buf and cursor[1] - 1 - state.spans[index].start or nil
    local generation, doc = state.generation, state.doc
    local entries = require("notebook.actions").list(require "notebook", state, index)
    if group then
        entries = vim.tbl_filter(function(entry)
            return entry.group == group
        end, entries)
    end
    assert(#entries > 0, "No actions available; apply cell edits and wait for execution to finish")
    vim.ui.select(entries, {
        prompt = group == "type" and "Notebook cell type" or "Notebook actions",
        format_item = function(entry)
            return entry.label .. "  ·  " .. entry.key
        end,
    }, function(entry)
        if not entry then
            return
        end
        local ok, err = pcall(function()
            assert(
                sessions[state.buf] == state and state.doc == doc and state.generation == generation,
                "Notebook changed; reopen the action picker"
            )
            assert(
                api.nvim_win_is_valid(win) and api.nvim_buf_is_valid(buf) and api.nvim_win_get_buf(win) == buf,
                "Notebook window changed; reopen the action picker"
            )
            api.nvim_set_current_win(win)
            if offset and state.spans[index] then
                cursor[1] = math.min(state.spans[index].finish, state.spans[index].start + offset) + 1
            end
            cursor[1] = math.min(cursor[1], api.nvim_buf_line_count(buf))
            cursor[2] = math.min(cursor[2], #api.nvim_buf_get_lines(buf, cursor[1] - 1, cursor[1], false)[1])
            api.nvim_win_set_cursor(win, cursor)
            entry.run()
        end)
        if not ok then
            notify(err, vim.log.levels.ERROR)
        end
    end)
end

local function open_editor(state, index, show)
    local cell = state.doc.data.cells[index]
    local existing = state.edits[index]
    if existing and api.nvim_buf_is_valid(existing) then
        if not show then
            return existing
        end
        local win = vim.fn.bufwinid(existing)
        if win > 0 then
            api.nvim_set_current_win(win)
        else
            vim.cmd.sbuffer(existing)
        end
        return existing
    end
    local buf = api.nvim_create_buf(true, false)
    state.edits[index] = buf
    state.editor_cells[buf] = cell
    vim.bo[buf].buftype = "acwrite"
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].swapfile = false
    vim.b[buf].notebook_view, vim.b[buf].notebook_cell = state.buf, index
    api.nvim_buf_set_name(buf, "notebook-cell://" .. state.buf .. "/" .. buf)
    api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(document.text(cell.source), "\n", { plain = true }))
    vim.bo[buf].modified = false
    api.nvim_create_autocmd("BufWriteCmd", {
        buffer = buf,
        callback = function()
            local ok, err = pcall(function()
                assert(sessions[state.buf] == state, "Notebook view was closed; reopen it before saving this cell")
                commit_editor(state, buf)
                notify "Cell updated; :NotebookSave writes the notebook file"
            end)
            if not ok then
                notify(err, vim.log.levels.ERROR)
            end
        end,
    })
    api.nvim_create_autocmd("BufWipeout", {
        buffer = buf,
        once = true,
        callback = function()
            state.editor_cells[buf] = nil
        end,
    })
    if show then
        vim.cmd "belowright split"
        api.nvim_win_set_buf(0, buf)
    end
    vim.bo[buf].filetype = cell.cell_type == "markdown" and "notebook"
        or cell.cell_type == "code" and document.language(state.doc)
        or "text"
    attach_keys(buf)
    if state.recovery then
        state.recovery:watch(buf)
    end
    return buf
end

function M.edit()
    local state = current()
    return open_editor(state, assert(selected(state), "Notebook has no cells"), true)
end

function M.edit_at(buf, index)
    local state = assert(sessions[buf], "Notebook view was closed")
    return open_editor(state, index, true)
end

M.commit_editor = commit_editor
M.open_editor = open_editor

return M
