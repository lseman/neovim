local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
vim.g.mapleader = " "
local api = vim.api
local notebook = require "notebook"
local function code(id, source)
    return {
        id = id,
        cell_type = "code",
        source = source,
        metadata = { custom = id },
        execution_count = 2,
        outputs = { { output_type = "stream", name = "stdout", text = "saved " .. id } },
    }
end
local path = vim.fn.tempname() .. ".ipynb"
vim.fn.writefile({
    vim.json.encode({
        nbformat = 4,
        nbformat_minor = 5,
        metadata = vim.empty_dict(),
        cells = {
            code("one", "first = 1"),
            code("two", "second = 2"),
            { id = "md", cell_type = "markdown", source = "# Title\n\nText", metadata = vim.empty_dict() },
        },
    }),
}, path)
notebook.setup({ recovery = false, images = false, math = false })
local buf = notebook.open(path)
local state = notebook.state(buf)
local function select(index)
    local win = vim.fn.bufwinid(buf)
    if win > 0 then
        api.nvim_set_current_win(win)
    else
        api.nvim_set_current_buf(buf)
    end
    if state.spans[index] then
        api.nvim_win_set_cursor(0, { state.spans[index].source + 1, 0 })
    end
end
select(1)
local first = state.doc.data.cells[1]
local editor = notebook.edit()
notebook.cell_action("move", { direction = 1 })
assert(state.doc.data.cells[2] == first and state.edits[2] == editor and vim.b[editor].notebook_cell == 2)
api.nvim_set_current_win(vim.fn.bufwinid(editor))
api.nvim_buf_set_lines(editor, 0, -1, false, { "first = 10" })
vim.cmd.write()
assert(
    state.doc.data.cells[2].source == "first = 10" and state.doc.data.cells[1].source == "second = 2",
    "an open editor must write to its cell after a move"
)
assert(vim.fn.maparg("u", "n", false, true).buffer ~= 1, "source editors retain native text undo")
select(2)
notebook.undo()
assert(state.doc.data.cells[2].source == "first = 1")
notebook.undo()
assert(state.doc.data.cells[1] == first and state.edits[1] == editor and vim.b[editor].notebook_cell == 1)
assert(not state.doc.dirty, "undoing back to the saved model clears the modified state")
api.nvim_set_current_win(vim.fn.bufwinid(editor))
api.nvim_win_set_cursor(0, { 1, 5 })
notebook.cell_action "split"
assert(first.source == "first" and state.doc.data.cells[2].source == " = 1")
notebook.undo()
assert(first.source == "first = 1" and #state.doc.data.cells == 3)
local select_type = vim.ui.select
vim.ui.select = function(items, _, callback)
    for _, action in ipairs(items) do
        if action.label == "Convert cell to markdown" then
            callback(action)
            return
        end
    end
    error "Markdown conversion missing"
end
notebook.actions "type"
vim.ui.select = select_type
assert(first.cell_type == "markdown", "type picker must apply the chosen type")
notebook.undo()
notebook.cell_action("type", { kind = "markdown" })
assert(vim.bo[editor].filetype == "notebook")
notebook.undo()
assert(vim.bo[editor].filetype == "python")
api.nvim_set_current_win(vim.fn.bufwinid(editor))
api.nvim_buf_set_lines(editor, 0, -1, false, { "first = 20" })
local before = vim.deepcopy(state.doc.data)
assert(not pcall(notebook.cell_action, "delete"), "structural edits must preserve unsaved source buffers")
assert(vim.deep_equal(before, state.doc.data) and vim.bo[editor].modified)
local old_select = vim.ui.select
vim.ui.select = function(items, _, callback)
    local apply
    for _, action in ipairs(items) do
        assert(action.label ~= "Delete cell", "unsafe structural actions should not appear")
        if action.label == "Apply cell edits" then
            apply = action
        end
    end
    assert(apply)
    callback(apply)
end
notebook.actions()
vim.ui.select = old_select
assert(state.doc.data.cells[1].source == "first = 20" and not vim.bo[editor].modified)
select(1)
vim.ui.select = function(items, opts, callback)
    assert(opts.format_item(items[1]):find(" · ", 1, true), "actions show their shortcuts")
    for _, action in ipairs(items) do
        if action.label == "Duplicate cell" then
            api.nvim_win_set_cursor(0, { state.spans[2].source + 1, 0 })
            callback(action)
            return
        end
    end
    error "duplicate action missing"
end
notebook.actions()
vim.ui.select = old_select
assert(
    state.doc.data.cells[2].source == "first = 20" and state.doc.data.cells[2].id ~= first.id,
    "picker actions retain the original cell selection"
)
notebook.undo()
select(1)
notebook.cell_action "merge"
assert(#state.doc.data.cells == 2 and state.doc.data.cells[1].source == "first = 20\n\nsecond = 2")
assert(api.nvim_buf_get_lines(editor, 0, -1, false)[3] == "second = 2", "merge updates an existing editor")
notebook.undo()
assert(#state.doc.data.cells == 3)
state.active = { cell = 1 }
assert(not pcall(notebook.cell_action, "move", { direction = 1 }), "cell reordering is blocked during execution")
local actions = require("notebook.actions").list(notebook, state, 1)
local interrupt = false
for _, action in ipairs(actions) do
    assert(action.label ~= "Delete cell")
    interrupt = interrupt or action.label == "Interrupt execution"
end
assert(interrupt)
state.active = nil
select(3)
notebook.run_advance()
assert(not state.worker, "advancing a Markdown cell must not start a kernel")
select(2)
local cleared = state.doc.data.cells[2]
notebook.clear_output()
assert(#cleared.outputs == 0)
notebook.undo()
-- Move back to the saved model, then exercise history across a save boundary.
notebook.undo()
assert(first.source == "first = 1")
notebook.cell_action "add"
notebook.save()
notebook.undo()
assert(state.doc.dirty)
notebook.redo()
assert(not state.doc.dirty, "redo to the saved model must become clean")
while #state.doc.data.cells > 0 do
    select(1)
    notebook.cell_action "delete"
end
assert(#state.spans == 0)
notebook.cell_action("add", { kind = "markdown" })
assert(#state.doc.data.cells == 1 and state.doc.data.cells[1].cell_type == "markdown")
api.nvim_buf_delete(buf, { force = true })
vim.fn.delete(path)
print "PASS: editor identity after moves/undo, type changes, dirty-buffer guards, contextual actions, source selection, merge, empty notebooks, and saved-state history"
