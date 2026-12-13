-- Restoring, comparing, exporting, and discarding recovery drafts.
local M = {}
local api = vim.api
local cells = require "notebook.cells"
local document = require "notebook.document"
local editing = require "notebook.editing"
local kernel = require "notebook.kernel"
local outline = require "notebook.outline"
local render = require "notebook.render"
local session = require "notebook.session"
local status = require "notebook.status"
local sessions = session.sessions
local options = session.options
local kernel_changed = session.kernel_changed
local notify = session.notify
local current = session.current
local refresh = session.refresh
local close_inspectors = session.close_inspectors
local idle_edit = session.idle_edit
local open_editor = require("notebook.cell_editor").open_editor

local function restore_preferences(state, preferences)
    if type(preferences) ~= "table" then
        return
    end
    for _, view in ipairs(type(preferences.outputs) == "table" and preferences.outputs or {}) do
        local index = type(view) == "table" and cells.resolve(state.doc, view.cell)
        if index then
            state.output_views[index] = { collapsed = view.collapsed == true, expanded = view.expanded == true }
        end
    end
end

local function restore_position(state, preferences)
    if type(preferences) ~= "table" then
        return
    end
    local cursor = preferences.cursor
    if type(cursor) == "table" then
        local index = cells.resolve(state.doc, cursor.cell)
        if index and state.spans[index] then
            if cursor.editing then
                open_editor(state, index, true)
                local row = math.max(1, math.min(api.nvim_buf_line_count(0), math.floor(tonumber(cursor.line) or 1)))
                local line = api.nvim_get_current_line()
                line = api.nvim_buf_get_lines(0, row - 1, row, false)[1]
                api.nvim_win_set_cursor(0, { row, math.max(0, math.min(#line, math.floor(tonumber(cursor.col) or 0))) })
            else
                local span = state.spans[index]
                local row =
                    math.max(span.start, math.min(span.finish, span.start + math.floor(tonumber(cursor.offset) or 0)))
                local line = api.nvim_buf_get_lines(state.buf, row, row + 1, false)[1]
                api.nvim_win_set_cursor(
                    0,
                    { row + 1, math.max(0, math.min(#line, math.floor(tonumber(cursor.col) or 0))) }
                )
            end
        end
    end
    outline.restore(state, type(preferences.sections) == "table" and preferences.sections or {})
end

local function hydrate_drafts(state, drafts)
    for _, draft in ipairs(drafts or {}) do
        local buf = open_editor(state, draft.index, false)
        api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(draft.source, "\n", { plain = true }))
        vim.bo[buf].modified = true
    end
end

local function rebind(state, data)
    local replacements = {}
    for index, old in ipairs(state.doc.data.cells) do
        local ref = cells.reference(state.doc, index)
        local at = cells.resolve({ data = data }, ref)
        if at then
            replacements[index] = data.cells[at]
        end
    end
    state.doc.data = data
    document.check_dirty(state.doc)
    state.states, state.queue, state.output_views = {}, {}, {}
    state.history = cells.history(state.doc)
    state.execution = setmetatable({}, { __mode = "k" })
    state.generation = state.generation + 1
    editing.sync(state, replacements, {})
end

local function apply_recovery(state, record)
    idle_edit(state)
    assert(
        not state.doc.dirty,
        "Save current notebook changes before restoring another draft; use recovery comparison or export meanwhile"
    )
    local disk = document.load(state.doc.path, options.max_file_bytes)
    assert(
        record.base == disk.fingerprint or record.base_model == disk.saved_model,
        "Notebook changed on disk; compare or export the recovery draft"
    )
    local data, drafts = state.recovery:prepare(record)
    render.build({ data = data, path = state.doc.path }, {}, options)
    close_inspectors(state)
    kernel.stop(state.worker)
    status.stop(state)
    state.worker, state.active, state.ready = nil, nil, false
    state.doc.fingerprint, state.doc.saved_model = disk.fingerprint, disk.saved_model
    rebind(state, data)
    document.check_dirty(state.doc)
    status.invalidate(state, "recovered output · rerun")
    restore_preferences(state, record.view)
    refresh(state)
    hydrate_drafts(state, drafts)
    api.nvim_set_current_buf(state.buf)
    restore_position(state, record.view)
    state.recovery:consume(record)
    state.recovery:flush()
    kernel_changed(state)
    notify(("Recovered notebook changes and %d cell draft(s); nothing was executed"):format(#drafts))
end

local function candidate(state)
    assert(state.recovery, "Notebook recovery is disabled")
    if state.recovery_choice then
        return state.recovery_choice
    end
    for _, record in ipairs(state.recovery:candidates()) do
        if not record.live then
            return record
        end
    end
    error "No inactive recovery drafts available"
end

local function recovery_current()
    local owner = vim.b.notebook_recovery_owner
    if owner then
        return assert(sessions[owner], "Recovery's notebook view was closed")
    end
    return current()
end

function M.recover()
    local state = recovery_current()
    assert(state.recovery, "Notebook recovery is disabled")
    local candidates = vim.tbl_filter(function(record)
        return not record.live
    end, state.recovery:candidates())
    state.recovery_available = #candidates
    assert(#candidates > 0, "No inactive recovery drafts available")
    local function choose(record)
        if not record or sessions[state.buf] ~= state then
            return
        end
        state.recovery_choice = record
        if record.compatible and not state.doc.dirty and not state.active and #state.queue == 0 then
            local ok, err = pcall(apply_recovery, state, record)
            if ok then
                state.recovery_choice = nil
                state.recovery_available = #candidates - 1
                return
            end
            notify(err, vim.log.levels.WARN)
        end
        require("notebook.recovery_view").open(state, record)
        notify "Recovery comparison opened; :NotebookRecoveryExport saves the draft to a separate file"
    end
    if #candidates == 1 then
        return choose(candidates[1])
    end
    vim.ui.select(candidates, {
        prompt = "Notebook recovery drafts",
        format_item = function(record)
            return os.date("%Y-%m-%d %H:%M:%S", math.floor(record.time))
                .. (record.compatible and " · matching notebook" or " · notebook changed on disk")
        end,
    }, choose)
end

function M.recovery_diff()
    local state = recovery_current()
    local record = candidate(state)
    state.recovery_choice = record
    return require("notebook.recovery_view").open(state, record)
end

function M.recovery_export(path)
    local state = recovery_current()
    local record = candidate(state)
    if not path or path == "" then
        return vim.ui.input({
            prompt = "Export recovered notebook: ",
            default = state.doc.path:gsub("%.ipynb$", "") .. ".recovered.ipynb",
            completion = "file",
        }, function(value)
            if value and value ~= "" and sessions[state.buf] == state then
                local ok, result = pcall(state.recovery.export, state.recovery, record, value)
                notify(
                    ok and ("Recovery exported to " .. result) or result,
                    ok and vim.log.levels.INFO or vim.log.levels.ERROR
                )
            end
        end)
    end
    local result = state.recovery:export(record, path)
    notify("Recovery exported to " .. result)
    return result
end

function M.recovery_discard()
    local state = recovery_current()
    local record = candidate(state)
    assert(not record.live, "Another Neovim instance is still editing this recovery draft")
    state.recovery:discard(record)
    state.recovery_choice = nil
    state.recovery_available = #vim.tbl_filter(function(entry)
        return not entry.live
    end, state.recovery:candidates())
    notify "Recovery draft discarded"
end

M.restore_preferences = restore_preferences
M.restore_position = restore_position
M.apply_recovery = apply_recovery

return M
