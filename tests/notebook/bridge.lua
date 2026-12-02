local result = vim.system({ "python3", "tests/notebook/bridge.py" }, { text = true }):wait()
assert(result.code == 0, result.stderr)
print "PASS: bridge reply/idle ordering, shell errors, aborted execution, and bounded burst draining"

vim.opt.rtp:prepend(vim.fn.getcwd() .. "/local/notebook.nvim")
local kernel = require "notebook.kernel"
local receive
kernel.start = function(_, callback)
    receive = callback
    return { closed = false }
end
local sent = {}
kernel.send = function(_, command)
    sent[#sent + 1] = command
end
kernel.stop = function(worker)
    if worker then
        worker.closed = true
    end
end
local notebook = require "notebook"
notebook.setup({ recovery = false, images = false, math = false })
local path = vim.fn.tempname() .. ".ipynb"
local cells = {}
for i = 1, 2 do
    cells[i] = {
        cell_type = "code",
        source = "print(" .. i .. ")",
        metadata = vim.empty_dict(),
        outputs = {},
        execution_count = vim.NIL,
    }
end
vim.fn.writefile({ vim.json.encode({ nbformat = 4, metadata = vim.empty_dict(), cells = cells }) }, path)
local buf = notebook.open(path)
local state = notebook.state(buf)
local function run(reply, iopub_error)
    notebook.run_all()
    receive({ event = "ready" })
    local id = state.active.id
    if iopub_error then
        receive({ event = "message", id = id, type = "error", content = iopub_error })
    end
    receive({ event = "done", id = id, content = reply })
    assert(not state.active and #state.queue == 0, "shell failures must cancel queued cells")
    assert(state.states[1] == "error" and state.states[2] == "queue cancelled")
    assert(#state.doc.data.cells[1].outputs == 1, "shell/IOPub errors must not be duplicated")
    assert(state.doc.data.cells[1].execution_count == reply.execution_count)
end
run({ status = "error", execution_count = 1, ename = "Failure", evalue = "shell error", traceback = {} })
assert(state.doc.data.cells[1].outputs[1].ename == "Failure")
run({ status = "aborted", execution_count = 2 })
assert(state.doc.data.cells[1].outputs[1].ename == "ExecutionAborted")
local failure = { ename = "ValueError", evalue = "bad", traceback = { "trace" } }
run(vim.tbl_extend("force", failure, { status = "error", execution_count = 3 }), failure)
local function late(id, text)
    receive({ event = "message", id = id, type = "stream", content = { name = "stdout", text = text } })
end
local function execute()
    notebook.run()
    local id = state.active.id
    receive({ event = "done", id = id, content = { status = "ok", execution_count = 4 } })
    return id
end
vim.api.nvim_win_set_cursor(0, { state.spans[1].source + 1, 0 })
local id = execute()
late(id, "late")
local original = state.doc.data.cells[1]
assert(original.outputs[1].text == "late", "idle output returns to its originating cell")
notebook.cell_action("move", { direction = 1 })
late(id, " moved")
assert(original.outputs[1].text == "late moved", "late output follows cell identity after a move")
local next_id = execute()
late(id, " stale")
assert(#original.outputs == 0, "rerunning rejects output from the old execution")
late(next_id, "new")
assert(original.outputs[1].text == "new")
receive({
    event = "message",
    id = next_id,
    type = "display_data",
    content = {
        data = { ["text/plain"] = "before" },
        metadata = {},
        transient = { display_id = "late-display" },
    },
})
receive({
    event = "message",
    id = next_id,
    type = "update_display_data",
    content = {
        data = { ["text/plain"] = "after" },
        metadata = {},
        transient = { display_id = "late-display" },
    },
})
assert(original.outputs[2].data["text/plain"] == "after", "late display updates retain display identity")
receive({ event = "message", id = next_id, type = "clear_output", content = { wait = true } })
late(next_id, "replacement")
late(next_id, " retained")
assert(#original.outputs == 1 and original.outputs[1].text == "replacement retained")
notebook.clear_output()
late(next_id, " cleared")
assert(#original.outputs == 0, "cleared output must not reappear")
id = execute()
require("notebook.document").set_source(state.doc, 2, "edited")
late(id, " edited")
assert(#original.outputs == 0, "edited source rejects late output")
id = execute()
notebook.restart()
late(id, " restarted")
assert(#original.outputs == 0, "restart invalidates background output")
receive({ event = "ready" })
id = execute()
notebook.cell_action "delete"
late(id, " deleted")
assert(#state.doc.data.cells == 1 and #state.doc.data.cells[1].outputs == 0)
assert(next(state.output_routes) == nil, "deleted cells release their execution routes")
print "PASS: late output, moved cells, rerun/edit/clear/delete guards, and route cleanup"
vim.api.nvim_buf_delete(buf, { force = true })
vim.fn.delete(path)
print "PASS: shell failure fallback, error deduplication, execution counts, and queue cancellation"
