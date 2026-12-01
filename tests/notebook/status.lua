local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local document = require "notebook.document"
local render = require "notebook.render"
local status = require "notebook.status"
local api = vim.api
local doc = { path = "timing.ipynb", data = { metadata = {}, cells = {} } }
for i = 1, 3 do
    doc.data.cells[i] = {
        cell_type = "code",
        source = "value = " .. i,
        outputs = {
            { output_type = "stream", name = "stdout", text = "saved" },
        },
        execution_count = i,
    }
end
local state = {
    buf = api.nvim_get_current_buf(),
    doc = doc,
    execution = {},
    states = { [1] = "running", [3] = "error" },
    active = { cell = 1 },
    queue = { { cell = 2 } },
}
local updates = 0
status.begin(state, 1, function()
    updates = updates + 1
end)
local clock = state.clock
local labels = status.labels(state)
assert(labels[1]:find("running", 1, true) and labels[2] == "queued #1")
assert(
    vim.wait(1600, function()
        return updates > 0
    end, 20),
    "running cells must refresh their visible elapsed time"
)
local projected, spans = render.build(doc, labels)
state.spans = spans
render.apply(state.buf, projected)
status.highlight(state, 2)
local namespace = api.nvim_get_namespaces()["notebook.cells"]
local marks = api.nvim_buf_get_extmarks(state.buf, namespace, 0, -1, { details = true })
local selected, running, failure = false, false, false
for _, mark in ipairs(marks) do
    selected = selected or mark[4].line_hl_group == "NotebookActiveCell"
    running = running or mark[4].sign_hl_group == "NotebookRunningCell"
    failure = failure or mark[4].sign_hl_group == "NotebookErrorCell"
end
assert(selected and running and failure, "active selection, running cell, and errors have distinct decorations")
status.finish(state, 1)
state.active, state.states[1] = nil, nil
assert(state.execution[doc.data.cells[1]].elapsed >= 0.8 and state.clock == nil and clock:is_closing())
document.set_source(doc, 1, "edited")
status.changed(state, 1)
labels = status.labels(state)
assert(labels[1]:find("edited", 1, true) and labels[2]:find("queued", 1, true))
assert(labels[3]:find("possibly stale", 1, true))
state.queue = {}
document.set_source(doc, 1, "value = 1")
status.changed(state, 1)
assert(not status.labels(state)[1]:find("edited", 1, true), "restoring the last-run source clears its edited marker")
status.invalidate(state, "kernel restarted · rerun")
assert(status.labels(state)[3]:find("kernel restarted", 1, true), "a restarted kernel marks previous outputs")
print "PASS: execution clock lifecycle, queue positions, selected/running/error decorations, elapsed time, and conservative stale-result hints"
