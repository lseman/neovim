local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
vim.g.mapleader = " "
local api = vim.api
local document = require "notebook.document"
local notebook = require "notebook"
local html = table.concat(vim.fn.readfile(root .. "/tests/fixtures/dataframe.html"), "\n")
local function cell(id, text, html_text)
    return {
        id = id,
        cell_type = "code",
        source = "df_" .. id,
        metadata = vim.empty_dict(),
        execution_count = 3,
        outputs = {
            { output_type = "stream", name = "stdout", text = text },
            {
                output_type = "display_data",
                data = { ["text/html"] = html_text, ["text/plain"] = "repr fallback" },
                metadata = vim.empty_dict(),
            },
        },
    }
end
local temp = vim.fn.tempname() .. ".ipynb"
vim.fn.writefile({
    vim.json.encode({
        nbformat = 4,
        nbformat_minor = 5,
        metadata = vim.empty_dict(),
        cells = {
            cell("one", ("line\n"):rep(12), html),
            cell("two", "other output", html .. html),
        },
    }),
}, temp)
notebook.setup({ recovery = false, images = false, math = false, max_output_lines = 3, max_table_rows = 1 })
local buf = notebook.open(temp)
local state = notebook.state(buf)
local original = vim.deepcopy(state.doc.data)
local function select(index)
    api.nvim_set_current_buf(buf)
    api.nvim_win_set_cursor(0, { state.spans[index].source + 1, 0 })
end
local function text()
    return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
end
assert(text():find("more output lines", 1, true))
local source_window = api.nvim_get_current_win()
vim.cmd.vsplit()
local other_window = api.nvim_get_current_win()
api.nvim_win_set_cursor(other_window, { state.spans[2].source + 1, 1 })
api.nvim_set_current_win(source_window)
select(1)
local before = api.nvim_buf_line_count(buf)
vim.cmd.NotebookOutputToggle()
assert(state.output_views[1].collapsed and api.nvim_buf_line_count(buf) < before)
assert(text():find("2 outputs hidden", 1, true) and text():find("df_one", 1, true))
assert(
    api.nvim_win_get_cursor(other_window)[1] == state.spans[2].source + 1,
    "collapsing output preserves another window's selected cell"
)
assert(
    vim.deep_equal(original, state.doc.data) and not state.doc.dirty and not vim.bo[buf].modified,
    "view-only changes must not dirty or modify notebook data"
)
vim.cmd.NotebookTable()
local inspector = api.nvim_get_current_buf()
assert(vim.bo[inspector].buftype == "nofile" and not vim.bo[inspector].modifiable and not vim.wo.wrap)
assert(
    table
        .concat(api.nvim_buf_get_lines(inspector, 0, -1, false), "\n")
        :find("long value that must remain intact in the full table view", 1, true)
)
assert(
    vim.b[inspector].notebook_cell == 1 and not state.worker,
    "full tables work from collapsed outputs without a kernel"
)
assert(vim.fn.maparg("<F5>", "n", false, true).desc == "Run current cell (F5)")
vim.fn.maparg("q", "n", false, true).callback()
assert(not api.nvim_buf_is_valid(inspector), "closing an inspector wipes its scratch buffer")
select(1)
vim.cmd.NotebookOutputExpand()
assert(state.output_views[1].expanded and not state.output_views[1].collapsed)
local cell_text =
    table.concat(api.nvim_buf_get_lines(buf, state.spans[1].start, state.spans[1].finish + 1, false), "\n")
assert(not cell_text:find("more output lines", 1, true) and not cell_text:find("Showing ", 1, true))
vim.cmd.NotebookOutputLimit()
assert(text():find("more output lines", 1, true) and not state.output_views[1].expanded)
vim.cmd "NotebookOutputToggle!"
assert(state.output_views[1].collapsed and state.output_views[2].collapsed)
vim.cmd "NotebookOutputToggle!"
assert(not state.output_views[1].collapsed and not state.output_views[2].collapsed)
select(2)
local old_select, requested = vim.ui.select, false
vim.ui.select = function(items, opts, callback)
    requested = #items == 2 and opts.format_item(items[2]):find("table 2", 1, true) ~= nil
    callback(items[2])
end
notebook.table_view()
vim.ui.select = old_select
assert(requested, "multiple saved tables must be selectable")
vim.fn.maparg("q", "n", false, true).callback()
select(2)
vim.cmd.NotebookOutputClear()
assert(#state.doc.data.cells[2].outputs == 0 and state.doc.data.cells[2].execution_count == vim.NIL)
assert(
    state.doc.dirty and vim.bo[buf].modified and vim.deep_equal(state.doc.data.cells[1], original.cells[1]),
    "clear changes only the selected cell and requires saving"
)
notebook.save()
assert(#document.load(temp).data.cells[2].outputs == 0 and not state.doc.dirty)
select(1)
vim.cmd "NotebookTable 1"
local remaining = api.nvim_get_current_buf()
api.nvim_buf_delete(buf, { force = true })
assert(not api.nvim_buf_is_valid(remaining), "closing the notebook also closes its table inspectors")
vim.fn.delete(temp)
print "PASS: output collapse/expand/limits, clean view state, multi-window cursors, full table inspectors, selection, clear/save, and cleanup"
