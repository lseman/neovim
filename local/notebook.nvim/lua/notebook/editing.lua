-- Reconcile positional UI state after an identity-preserving document transaction.
local M = {}
local api = vim.api
local document = require "notebook.document"

function M.sync(state, before, changed)
    local positions = {}
    for index, cell in ipairs(state.doc.data.cells) do
        positions[cell] = index
    end
    local function remap(values)
        local result = {}
        for index, value in pairs(values) do
            local at = positions[before[index]]
            if at then
                result[at] = value
            end
        end
        return result
    end
    local edits = remap(state.edits)
    for index, buf in pairs(state.edits) do
        if api.nvim_buf_is_valid(buf) then
            local cell = before[index]
            local at = positions[cell]
            if not at then
                assert(not vim.bo[buf].modified, "Save cell edits before deleting a cell")
                api.nvim_buf_delete(buf, { force = true })
            else
                vim.b[buf].notebook_cell = at
                state.editor_cells[buf] = cell
                if not vim.bo[buf].modified then
                    local source = vim.split(document.text(cell.source), "\n", { plain = true })
                    if not vim.deep_equal(api.nvim_buf_get_lines(buf, 0, -1, false), source) then
                        api.nvim_buf_set_lines(buf, 0, -1, false, source)
                        vim.bo[buf].modified = false
                    end
                end
                local ft = cell.cell_type == "markdown" and "notebook"
                    or cell.cell_type == "code" and document.language(state.doc)
                    or "text"
                if vim.bo[buf].filetype ~= ft then
                    vim.bo[buf].filetype = ft
                end
            end
        end
    end
    state.edits, state.states, state.output_views = edits, remap(state.states), remap(state.output_views)
    for cell in pairs(changed or {}) do
        local at = positions[cell]
        if at then
            state.states[at] = nil
        end
    end
    local clear = {}
    for index, pending in pairs(state.doc.clear or {}) do
        local at = positions[before[index]]
        if at then
            clear[at] = pending
        end
    end
    state.doc.clear = clear
    for id, entries in pairs(state.doc.displays or {}) do
        local retained = {}
        for _, entry in ipairs(entries) do
            local cell = before[entry.cell]
            local at = positions[cell]
            if at then
                for _, output in ipairs(cell.outputs or {}) do
                    if output == entry.output then
                        retained[#retained + 1] = { cell = at, output = output }
                        break
                    end
                end
            end
        end
        state.doc.displays[id] = retained
    end
end

function M.cell(state, buf)
    for index, editor in pairs(state.edits) do
        if editor == buf then
            return state.doc.data.cells[index], index
        end
    end
end

function M.can_split(state, index)
    local buf = api.nvim_get_current_buf()
    local _, edited = M.cell(state, buf)
    if edited then
        return edited == index
    end
    if buf ~= state.buf or not state.spans[index] then
        return false
    end
    local row = api.nvim_win_get_cursor(0)[1] - state.spans[index].source
    local source = vim.split(document.text(state.doc.data.cells[index].source), "\n", { plain = true })
    return row >= 1 and row <= #source
end

function M.source_position(state, index)
    assert(M.can_split(state, index), "Move into the cell source before splitting")
    local cursor = api.nvim_win_get_cursor(0)
    if M.cell(state, api.nvim_get_current_buf()) then
        return cursor[1], cursor[2]
    end
    local source = vim.split(document.text(state.doc.data.cells[index].source), "\n", { plain = true })
    return math.max(1, math.min(#source, cursor[1] - state.spans[index].source)), cursor[2]
end

return M
