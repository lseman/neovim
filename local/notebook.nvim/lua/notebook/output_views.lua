-- Collapsing, expanding, clearing, and inspecting saved cell output.
local M = {}
local api = vim.api
local cells = require "notebook.cells"
local editing = require "notebook.editing"
local session = require "notebook.session"
local tables = require "notebook.tables"
local sessions = session.sessions
local notify = session.notify
local current = session.current
local selected = session.selected
local refresh = session.refresh
local close_inspectors = session.close_inspectors
local idle_edit = session.idle_edit
local attach_keys = require("notebook.keys").attach

local function cell_output(state)
    local index = assert(selected(state), "Notebook has no cells")
    local cell = state.doc.data.cells[index]
    assert(cell.cell_type == "code", "Select a code cell with output")
    state.output_views[index] = state.output_views[index] or {}
    return index, cell, state.output_views[index]
end

function M.toggle_output(all)
    local state = current()
    if all then
        local collapse = false
        for index, cell in ipairs(state.doc.data.cells) do
            if cell.cell_type == "code" and #cell.outputs > 0 and not (state.output_views[index] or {}).collapsed then
                collapse = true
                break
            end
        end
        for index, cell in ipairs(state.doc.data.cells) do
            if cell.cell_type == "code" then
                state.output_views[index] = state.output_views[index] or {}
                state.output_views[index].collapsed = collapse
            end
        end
    else
        local _, _, view = cell_output(state)
        view.collapsed = not view.collapsed
    end
    refresh(state)
    if state.recovery then
        state.recovery:view_changed()
    end
end

-- nil toggles from the mapping; commands explicitly expand or restore limits.
function M.expand_output(expand)
    local state = current()
    local _, _, view = cell_output(state)
    if expand == nil then
        expand = not view.expanded
    end
    view.expanded, view.collapsed = expand, false
    refresh(state)
    if state.recovery then
        state.recovery:view_changed()
    end
end

function M.clear_output()
    local state = current()
    local index = cell_output(state)
    idle_edit(state)
    local _, before, changed = cells.apply(state.history, "clear", index)
    if before then
        close_inspectors(state)
        editing.sync(state, before, changed)
    end
    refresh(state)
    if state.recovery then
        state.recovery:changed()
    end
    notify "Cell output cleared; :NotebookSave writes the notebook file"
end

local function inspect_table(state, index, entry)
    assert(sessions[state.buf] == state, "Notebook view was closed")
    local text = tables.format(entry.data)
    local buf = api.nvim_create_buf(false, true)
    state.inspectors[buf] = true
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.b[buf].notebook_view, vim.b[buf].notebook_cell = state.buf, index
    api.nvim_buf_set_lines(buf, 0, -1, false, text)
    vim.bo[buf].modifiable, vim.bo[buf].readonly = false, true
    vim.bo[buf].filetype = "text"
    api.nvim_create_autocmd("BufWipeout", {
        buffer = buf,
        once = true,
        callback = function()
            state.inspectors[buf] = nil
        end,
    })
    vim.cmd "botright split"
    api.nvim_win_set_buf(0, buf)
    vim.wo.wrap, vim.wo.linebreak = false, false
    vim.wo.foldmethod = "manual"
    vim.wo.number, vim.wo.relativenumber, vim.wo.spell = false, false, false
    vim.wo.signcolumn = "no"
    vim.wo.cursorline = true
    vim.wo.winbar = ("Table · Cell %d · %d rows × %d columns · q close · zH/zL scroll"):format(
        index,
        #entry.data.rows,
        #entry.data.headers
    )
    attach_keys(buf)
    vim.keymap.set("n", "q", function()
        if #api.nvim_tabpage_list_wins(0) > 1 then
            vim.cmd.close()
        else
            api.nvim_buf_delete(buf, { force = true })
        end
    end, { buffer = buf, silent = true, desc = "Close notebook table" })
    return buf
end

function M.table_view(number)
    local state = current()
    local index, cell = cell_output(state)
    local found = tables.from_cell(cell)
    assert(#found > 0, "This cell has no saved HTML tables")
    if number then
        return inspect_table(state, index, assert(found[number], "Table number is out of range"))
    end
    if api.nvim_get_current_buf() == state.buf then
        local row = api.nvim_win_get_cursor(0)[1]
        for _, entry in ipairs(state.tables or {}) do
            if entry.cell == index and row >= entry.row and row <= entry.finish then
                return inspect_table(state, index, entry)
            end
        end
    end
    if #found == 1 then
        return inspect_table(state, index, found[1])
    end
    local requested_doc = state.doc
    vim.ui.select(found, {
        prompt = "Notebook table",
        format_item = function(entry)
            return ("Output %d · table %d · %d rows × %d columns"):format(
                entry.output,
                entry.number,
                #entry.data.rows,
                #entry.data.headers
            )
        end,
    }, function(entry)
        if entry and sessions[state.buf] == state and state.doc == requested_doc then
            inspect_table(state, index, entry)
        end
    end)
end

return M
