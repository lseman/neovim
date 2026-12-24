local M = {}
local api = vim.api
local ns = api.nvim_create_namespace "notebook.python"
function M.sync(session)
    local lines, spans = {}, {}
    for index, cell in ipairs(session.state.doc.data.cells) do
        if cell.cell_type == "code" then
            local editor = session.state.edits[index]
            local source = editor and api.nvim_buf_is_loaded(editor) and api.nvim_buf_get_lines(editor, 0, -1, false)
                or vim.split(require("notebook.document").text(cell.source), "\n", { plain = true })
            spans[index] = { first = #lines, last = #lines + #source }
            vim.list_extend(lines, source)
            vim.list_extend(lines, { "", "" })
        end
    end
    if #lines == 0 then
        lines = { "" }
    end
    session.spans = spans
    if not vim.deep_equal(lines, api.nvim_buf_get_lines(session.buf, 0, -1, false)) then
        session.diagnostics = nil
        api.nvim_buf_set_lines(session.buf, 0, -1, false, lines)
        for editor in pairs(session.state.editor_cells) do
            vim.diagnostic.reset(ns, editor)
        end
    end
end

function M.diagnostics(session, items)
    for editor, cell in pairs(session.state.editor_cells) do
        local index = require("notebook.cells").index(session.state.doc, cell)
        local span = session.spans[index]
        if api.nvim_buf_is_loaded(editor) and not span then
            vim.diagnostic.reset(ns, editor)
        end
        if span and api.nvim_buf_is_loaded(editor) then
            local local_items = {}
            for _, item in ipairs(items) do
                if item.lnum >= span.first and item.lnum < span.last then
                    local copy = vim.deepcopy(item)
                    copy.lnum = copy.lnum - span.first
                    copy.end_lnum = math.min(item.end_lnum or item.lnum, span.last - 1) - span.first
                    local_items[#local_items + 1] = copy
                end
            end
            vim.diagnostic.set(ns, editor, local_items)
        end
    end
end

function M.clear(editor)
    vim.diagnostic.reset(ns, editor)
end
return M
