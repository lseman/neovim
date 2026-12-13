-- Open notebook sessions and the view operations every other module shares.
local M = {}
local api = vim.api
local cells = require "notebook.cells"
local document = require "notebook.document"
local images = require "notebook.images"
local kernel = require "notebook.kernel"
local outline = require "notebook.outline"
local render = require "notebook.render"
local status = require "notebook.status"

-- Shared by reference: setup() fills options in place.
local sessions = {}
local options = {}

local function kernel_changed(state)
    api.nvim_exec_autocmds("User", { pattern = "NotebookKernelChanged", modeline = false, data = { buf = state.buf } })
end

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, { title = "Notebook" })
end

local function current()
    local buf = api.nvim_get_current_buf()
    local view = vim.b[buf].notebook_view or buf
    return assert(sessions[view], "Open a notebook with :NotebookOpen first")
end

local function selected(state)
    local edit = vim.b.notebook_cell
    if edit then
        return edit
    end
    return render.cell_at(state.spans, api.nvim_win_get_cursor(0)[1] - 1)
end

local function refresh(state)
    if sessions[state.buf] ~= state or not api.nvim_buf_is_valid(state.buf) then
        return
    end
    local present, forgotten = {}, {}
    for _, cell in ipairs(state.doc.data.cells) do
        present[cell] = true
    end
    for id, route in pairs(state.output_routes or {}) do
        if
            not present[route.cell]
            or route.cell.outputs ~= route.outputs
            or document.text(route.cell.source) ~= route.code
        then
            state.output_routes[id] = nil
            forgotten[#forgotten + 1] = id
        end
    end
    if #forgotten > 0 and state.worker and not state.worker.closed then
        kernel.send(state.worker, { op = "forget", ids = forgotten })
    end
    local closed_sections = outline.capture_windows(state)
    local positions = {}
    for _, win in ipairs(vim.fn.win_findbuf(state.buf)) do
        local cursor = api.nvim_win_get_cursor(win)
        local index = render.cell_at(state.spans or {}, cursor[1] - 1)
        positions[win] = {
            index = index,
            cell = state.rendered_cells and state.rendered_cells[index],
            offset = index and cursor[1] - 1 - state.spans[index].start or 0,
            col = cursor[2],
        }
    end
    local lines, spans, placements, highlights, found =
        render.build(state.doc, status.labels(state), options, state.output_views)
    vim.bo[state.buf].modifiable = true
    render.apply(state.buf, lines)
    render.decorate(state.buf, highlights)
    vim.bo[state.buf].modifiable = false
    vim.bo[state.buf].modified = state.doc.dirty
    state.spans, state.tables = spans, found
    state.rendered_cells = vim.list_extend({}, state.doc.data.cells)
    images.update(state.buf, placements)
    for win, position in pairs(positions) do
        local index = position.cell and cells.index(state.doc, position.cell) or position.index
        index = index and math.min(index, #spans)
        if api.nvim_win_is_valid(win) and index and spans[index] then
            local span = spans[index]
            local row = math.min(span.finish, span.start + position.offset)
            api.nvim_win_set_cursor(win, { row + 1, math.min(position.col, #lines[row + 1]) })
        end
    end
    if options.on_refresh then
        options.on_refresh(state)
    end
    local _, sections_changed = outline.update(state)
    if sections_changed then
        for win, sections in pairs(closed_sections) do
            if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == state.buf then
                outline.restore(state, sections, win)
            end
        end
    end
    status.highlight(state, api.nvim_get_current_buf() == state.buf and selected(state) or state.focused)
end

local function close_inspectors(state)
    for _, buf in ipairs(vim.tbl_keys(state.inspectors)) do
        if api.nvim_buf_is_valid(buf) then
            pcall(api.nvim_buf_delete, buf, { force = true })
        end
    end
end

local function redraw(state)
    if state.redraw then
        return
    end
    state.redraw = true
    vim.defer_fn(function()
        state.redraw = false
        if sessions[state.buf] == state then
            refresh(state)
        end
    end, 30)
end

local function edits_saved(state)
    for _, buf in pairs(state.edits) do
        assert(
            not api.nvim_buf_is_valid(buf) or not vim.bo[buf].modified,
            "Save cell edits with :write before running or saving"
        )
    end
end

local function focus(state, index)
    local win = vim.fn.bufwinid(state.buf)
    if win > 0 then
        api.nvim_set_current_win(win)
    else
        api.nvim_set_current_buf(state.buf)
    end
    if state.spans[index] then
        api.nvim_win_set_cursor(0, { state.spans[index].start + 1, 0 })
    end
    status.highlight(state, index)
end

local function idle_edit(state)
    edits_saved(state)
    assert(
        not state.active and #state.queue == 0,
        "Wait for execution to finish or stop the kernel before changing cells"
    )
end

local function guarded(callback)
    return function(...)
        local ok, result = pcall(callback, ...)
        if not ok then
            notify(result, vim.log.levels.ERROR)
        end
        return ok and result or nil
    end
end

M.sessions = sessions
M.options = options
M.kernel_changed = kernel_changed
M.notify = notify
M.current = current
M.selected = selected
M.refresh = refresh
M.redraw = redraw
M.close_inspectors = close_inspectors
M.edits_saved = edits_saved
M.idle_edit = idle_edit
M.focus = focus
M.guarded = guarded

return M
