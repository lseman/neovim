-- Execution clocks and stale-result hints live outside saved notebook metadata.
local M = {}
local api = vim.api
local document = require "notebook.document"
local ns = api.nvim_create_namespace "notebook.cells"

function M.begin(state, index, redraw)
    local cell = state.doc.data.cells[index]
    state.execution[cell] = { started = vim.uv.hrtime(), source = document.text(cell.source) }
    if state.clock then
        return
    end
    state.clock = assert(vim.uv.new_timer())
    local clock = state.clock
    state.clock:start(
        1000,
        1000,
        vim.schedule_wrap(function()
            if state.clock ~= clock then
                return
            end
            if api.nvim_buf_is_valid(state.buf) and state.active then
                redraw(state)
            else
                M.stop(state)
            end
        end)
    )
end

function M.stop(state)
    if state.clock then
        state.clock:stop()
        state.clock:close()
        state.clock = nil
    end
end

function M.finish(state, index)
    local timing = state.execution[state.doc.data.cells[index]]
    if timing and timing.started then
        timing.elapsed = (vim.uv.hrtime() - timing.started) / 1e9
        timing.started = nil
    end
    M.stop(state)
end

function M.invalidate(state, reason)
    for _, cell in ipairs(state.doc.data.cells) do
        if cell.cell_type == "code" and #(cell.outputs or {}) > 0 then
            local timing = state.execution[cell] or {}
            timing.stale, timing.invalidated = reason, true
            state.execution[cell] = timing
        end
    end
end

function M.changed(state, index)
    for at = index, #state.doc.data.cells do
        local cell = state.doc.data.cells[at]
        if cell.cell_type == "code" and (at == index or #(cell.outputs or {}) > 0) then
            local timing = state.execution[cell] or {}
            if
                at == index
                and timing.source == document.text(cell.source)
                and not timing.started
                and not timing.invalidated
            then
                timing.stale = nil
            else
                timing.stale = at == index and "edited · rerun" or "possibly stale · upstream edited"
            end
            state.execution[cell] = timing
        end
    end
end

function M.labels(state)
    local labels = vim.tbl_extend("force", {}, state.states)
    if state.active and (not labels[state.active.cell] or labels[state.active.cell] == "queued") then
        labels[state.active.cell] = "running"
    end
    for index, cell in ipairs(state.doc.data.cells) do
        local timing = state.execution[cell]
        local parts = {}
        if labels[index] then
            parts[#parts + 1] = labels[index]
        end
        if timing then
            local elapsed = timing.started and (vim.uv.hrtime() - timing.started) / 1e9 or timing.elapsed
            if elapsed then
                parts[#parts + 1] = ("%.1fs"):format(elapsed)
            end
            if timing.stale then
                parts[#parts + 1] = timing.stale
            end
        end
        if #parts > 0 then
            labels[index] = table.concat(parts, " · ")
        end
    end
    for number, item in ipairs(state.queue) do
        if not state.active or state.active.cell ~= item.cell then
            labels[item.cell] = "queued #" .. number
        end
    end
    return labels
end

function M.highlight(state, selected)
    if not api.nvim_buf_is_valid(state.buf) then
        return
    end
    local index = selected or state.focused
    if not index or not state.spans[index] then
        api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
        state.focused, state.focus_tick = nil, nil
        return
    end
    if state.focused == index and state.focus_tick == api.nvim_buf_get_changedtick(state.buf) then
        return
    end
    state.focused, state.focus_tick = index, api.nvim_buf_get_changedtick(state.buf)
    api.nvim_set_hl(0, "NotebookActiveCell", { link = "CursorLine", default = true })
    api.nvim_set_hl(0, "NotebookCellSign", { link = "DiagnosticInfo", default = true })
    api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
    api.nvim_buf_set_extmark(state.buf, ns, state.spans[index].start, 0, {
        line_hl_group = "NotebookActiveCell",
        sign_text = "▎",
        sign_hl_group = "NotebookCellSign",
        priority = 230,
    })
    api.nvim_set_hl(0, "NotebookRunningCell", { link = "DiagnosticInfo", default = true })
    api.nvim_set_hl(0, "NotebookErrorCell", { link = "DiagnosticError", default = true })
    for at, label in pairs(state.states) do
        if state.spans[at] and (label == "error" or label == "kernel error") then
            api.nvim_buf_set_extmark(state.buf, ns, state.spans[at].start, 0, {
                sign_text = "×",
                sign_hl_group = "NotebookErrorCell",
                priority = 240,
            })
        end
    end
    if state.active and state.spans[state.active.cell] then
        api.nvim_buf_set_extmark(state.buf, ns, state.spans[state.active.cell].start, 0, {
            sign_text = "▶",
            sign_hl_group = "NotebookRunningCell",
            priority = 250,
        })
    end
end

return M
