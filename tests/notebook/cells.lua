local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local cells = require "notebook.cells"
local document = require "notebook.document"
local function code(id, source)
    return {
        id = id,
        cell_type = "code",
        source = source,
        metadata = { tags = { id } },
        outputs = { { output_type = "stream", name = "stdout", text = id } },
        execution_count = 4,
    }
end
local doc = {
    path = "cells.ipynb",
    data = {
        nbformat = 4,
        nbformat_minor = 5,
        metadata = vim.empty_dict(),
        cells = {
            code("one", "first\nsecond"),
            code("two", "third"),
            { id = "md", cell_type = "markdown", source = "# Title", metadata = vim.empty_dict() },
        },
    },
}
local history = cells.history(doc)
local original = vim.deepcopy(doc.data)
local first, second = doc.data.cells[1], doc.data.cells[2]
cells.apply(history, "move", 1, { direction = 1 })
assert(doc.data.cells[2] == first and doc.data.cells[1] == second)
second.outputs[1].text = "new kernel output"
cells.undo(history)
assert(
    doc.data.cells[1] == first and doc.data.cells[2].outputs[1].text == "new kernel output",
    "undoing a move must preserve later results"
)
second.outputs[1].text = "two"
document.check_dirty(doc)
assert(not doc.dirty)
cells.redo(history)
cells.undo(history)
local inserted = cells.apply(history, "add", 1, { above = true, kind = "markdown" })
assert(inserted == 1 and doc.data.cells[1].id ~= first.id and doc.data.cells[1].cell_type == "markdown")
assert(#history.redo == 0, "a new edit clears redo history")
cells.undo(history)
cells.apply(history, "duplicate", 1)
assert(
    doc.data.cells[2].source == first.source and doc.data.cells[2].id ~= first.id and #doc.data.cells[2].outputs == 0
)
cells.undo(history)
cells.apply(history, "split", 1, { line = 2, col = 3 })
assert(first.source == "first\nsec" and doc.data.cells[2].source == "ond" and #first.outputs == 0)
cells.undo(history)
assert(
    vim.deep_equal(doc.data, original) and not doc.dirty,
    "undo split restores metadata, outputs, execution count, and clean state"
)
cells.apply(history, "merge", 1)
assert(first.source == "first\nsecond\n\nthird" and #doc.data.cells == 2 and #first.outputs == 0)
assert(vim.deep_equal(first.metadata.tags, { "one", "two" }))
cells.undo(history)
assert(doc.data.cells[2] == second and vim.deep_equal(doc.data, original))
cells.apply(history, "type", 1, { kind = "markdown" })
assert(first.cell_type == "markdown" and first.outputs == nil)
cells.undo(history)
assert(first.cell_type == "code" and first.execution_count == 4)
cells.apply(history, "clear", 1)
assert(#first.outputs == 0)
cells.undo(history)
assert(#first.outputs == 1 and first.execution_count == 4)
cells.apply(history, "source", 1, { source = "changed" })
assert(first.source == "changed")
cells.undo(history)
assert(first.source == "first\nsecond" and not doc.dirty)
cells.apply(history, "delete", 1)
assert(cells.index(doc, first) == nil)
cells.undo(history)
assert(doc.data.cells[1] == first)
local before = vim.deepcopy(doc.data)
assert(not pcall(cells.apply, history, "merge", 2), "mixed cell types must not merge")
assert(vim.deep_equal(doc.data, before))
local empty = { data = { metadata = {}, cells = {} } }
local empty_history = cells.history(empty)
cells.apply(empty_history, "add", 1, { kind = "code" })
assert(#empty.data.cells == 1 and empty.data.cells[1].execution_count == vim.NIL)
cells.undo(empty_history)
assert(#empty.data.cells == 0)
print "PASS: stable cell identity, unique IDs, add/delete/duplicate/move/split/merge/type, undo/redo, retained results, and clean-state restoration"
