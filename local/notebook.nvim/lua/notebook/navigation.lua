-- Cell jumps, the outline picker, and section folds.
local M = {}
local api = vim.api
local cells = require "notebook.cells"
local document = require "notebook.document"
local editing = require "notebook.editing"
local outline = require "notebook.outline"
local session = require "notebook.session"
local status = require "notebook.status"
local sessions = session.sessions
local notify = session.notify
local current = session.current
local selected = session.selected
local refresh = session.refresh
local focus = session.focus

function M.jump(direction)
    local state = current()
    if #state.spans == 0 then
        return
    end
    local index = selected(state) or 1
    if api.nvim_get_current_buf() ~= state.buf then
        local win = vim.fn.bufwinid(state.buf)
        if win > 0 then
            api.nvim_set_current_win(win)
        else
            api.nvim_set_current_buf(state.buf)
        end
    end
    index = math.max(1, math.min(#state.spans, index + direction * vim.v.count1))
    api.nvim_win_set_cursor(0, { state.spans[index].start + 1, 0 })
end

function M.outline(filter)
    local state = current()
    filter = filter or "all"
    assert(
        vim.tbl_contains({ "all", "headings", "errors", "running" }, filter),
        "Choose all, headings, errors, or running"
    )
    local entries = outline.entries(state, filter)
    assert(#entries > 0, "No matching notebook outline entries")
    local doc = state.doc
    vim.ui.select(entries, {
        prompt = "Notebook outline · " .. filter,
        format_item = function(entry)
            return string.rep("  ", math.min(entry.depth - 1, 6))
                .. entry.title
                .. " · cell "
                .. entry.index
                .. (entry.status and " · " .. entry.status or "")
        end,
    }, function(entry)
        if not entry then
            return
        end
        local ok, err = pcall(function()
            assert(sessions[state.buf] == state and state.doc == doc, "Notebook was reloaded; reopen the outline")
            local index = assert(cells.index(state.doc, entry.cell), "Cell was removed; reopen the outline")
            if filter == "errors" then
                state.output_views[index] = state.output_views[index] or {}
                state.output_views[index].collapsed = false
                refresh(state)
            end
            focus(state, index)
            if filter == "errors" and state.spans[index].output then
                api.nvim_win_set_cursor(0, { state.spans[index].output + 1, 0 })
            elseif document.text(entry.cell.source) == entry.source then
                api.nvim_win_set_cursor(0, { state.spans[index].source + entry.line, 0 })
            end
            vim.cmd "normal! zv"
            status.highlight(state, index)
            if state.recovery then
                state.recovery:view_changed()
            end
        end)
        if not ok then
            notify(err, vim.log.levels.ERROR)
        end
    end)
end

function M.fold_section(close)
    local state = current()
    if api.nvim_get_current_buf() ~= state.buf then
        local index = selected(state) or 1
        local source_line = editing.cell(state, api.nvim_get_current_buf()) and api.nvim_win_get_cursor(0)[1]
        focus(state, index)
        if source_line then
            api.nvim_win_set_cursor(0, { state.spans[index].source + source_line, 0 })
        end
    end
    outline.fold(state, close)
    if state.recovery then
        state.recovery:view_changed()
    end
end

return M
