local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local api = vim.api
local notebook = require "notebook"
local outline = require "notebook.outline"
local path = vim.fn.tempname() .. ".ipynb"
local function md(id, source)
    return { id = id, cell_type = "markdown", source = source, metadata = vim.empty_dict() }
end
local function code(id, source, outputs)
    return {
        id = id,
        cell_type = "code",
        source = source,
        metadata = vim.empty_dict(),
        outputs = outputs or {},
        execution_count = vim.NIL,
    }
end
vim.fn.writefile({
    vim.json.encode({
        nbformat = 4,
        nbformat_minor = 5,
        metadata = vim.empty_dict(),
        cells = {
            md(
                "chapter",
                "# Chapter one\n\nIntro\n\n## Details\n\n```python\n# not a heading\n```\n\n$$\nx = 1\n----\n$$"
            ),
            code("first", "# Load data\nvalue = 1"),
            md("next", "Chapter two\n===\n\nSecond chapter"),
            code(
                "failure",
                "raise ValueError('error')",
                { { output_type = "error", ename = "ValueError", evalue = "error", traceback = { "error" } } }
            ),
        },
    }),
}, path)
notebook.setup({ images = false, math = false, recovery = false })
local buf = notebook.open(path)
local original_foldexpr = vim.wo.foldexpr
local state = notebook.state(buf)
local entries = outline.entries(state)
assert(#entries == 5 and entries[1].title == "Chapter one" and entries[2].title == "Details")
assert(entries[3].title == "# Load data" and entries[4].title == "Chapter two")
assert(#outline.entries(state, "headings") == 3 and #outline.entries(state, "errors") == 1)
state.active = { cell = 2 }
assert(#outline.entries(state, "running") == 1)
state.active = nil
api.nvim_win_set_cursor(0, { state.spans[2].source + 1, 0 })
notebook.fold_section(true)
local closed = outline.capture(state)
assert(#closed == 1 and closed[1].title == "Details")
assert(vim.fn.foldclosed(state.spans[2].source + 1) ~= -1, "a section fold must span following code cells")
local old_select = vim.ui.select
vim.ui.select = function(items, opts, callback)
    assert(opts.format_item(items[3]):find("cell 2", 1, true))
    callback(items[3])
end
notebook.outline()
vim.ui.select = old_select
assert(vim.fn.foldclosed(api.nvim_win_get_cursor(0)[1]) == -1, "outline jumps reveal folded cells")
assert(require("notebook.render").cell_at(state.spans, api.nvim_win_get_cursor(0)[1] - 1) == 2)
-- Layout changes must keep the logical section closed, rather than folding another cell.
notebook.fold_section(true)
local original_window = api.nvim_get_current_win()
vim.cmd.vsplit()
local second_window = api.nvim_get_current_win()
notebook.fold_section(false)
assert(vim.fn.foldclosed(state.spans[2].source + 1) == -1)
assert(api.nvim_win_call(original_window, function()
    return vim.fn.foldclosed(state.spans[2].source + 1)
end) ~= -1, "fold state remains independent in different notebook windows")
local cell = state.doc.data.cells[2]
require("notebook.output").apply(state.doc, 2, "stream", { name = "stdout", text = ("extra\n"):rep(30) })
notebook.save()
assert(vim.fn.foldclosed(state.spans[2].source + 1) == -1)
assert(api.nvim_win_call(original_window, function()
    return vim.fn.foldclosed(state.spans[2].source + 1)
end) ~= -1, "output growth preserves each window's own folds")
api.nvim_win_close(second_window, true)
notebook.fold_section(false)
assert(vim.fn.foldclosed(state.spans[2].source + 1) == -1)
state.output_views[4] = { collapsed = true }
local select_error = vim.ui.select
vim.ui.select = function(items, _, callback)
    callback(items[1])
end
notebook.outline "errors"
vim.ui.select = select_error
assert(
    not state.output_views[4].collapsed and api.nvim_win_get_cursor(0)[1] == state.spans[4].output + 1,
    "jumping to an error reveals its output"
)
vim.cmd.new()
assert(vim.wo.foldexpr == original_foldexpr, "notebook folds must not leak into ordinary buffers")
vim.cmd.close()
assert(not state.worker, "navigation and folding never start a kernel")
api.nvim_buf_delete(buf, { force = true })
vim.fn.delete(path)
print "PASS: heading/cell outline, fenced examples, setext headings, saved errors, running filters, section folds, navigation, and output growth"
