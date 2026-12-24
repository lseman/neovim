local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local api = vim.api
local kernel = require "notebook.kernel"
local starts, sent, receive = 0, {}, nil
kernel.start = function(_, callback)
    starts, receive = starts + 1, callback
    return { closed = false, python = "test" }
end
kernel.send = function(_, command)
    sent[#sent + 1] = command
end
kernel.stop = function(worker)
    if worker then
        worker.closed = true
    end
end
kernel.discover = function()
    error "kernel discovery must wait for dependency setup"
end
local ready = false
local notebook = require "notebook"
notebook.setup({
    recovery = false,
    images = false,
    math = false,
    before_start = function(context)
        assert(context.path)
        return ready
    end,
})
local path = vim.fn.tempname() .. ".ipynb"
local cells = {}
for index = 1, 2 do
    cells[index] = {
        cell_type = "code",
        source = "print(" .. index .. ")",
        metadata = {},
        outputs = {},
        execution_count = vim.NIL,
    }
end
vim.fn.writefile({ vim.json.encode({ nbformat = 4, metadata = {}, cells = cells }) }, path)
local buf = notebook.open(path)
local state = notebook.state(buf)
notebook.run_all()
assert(starts == 0 and #state.queue == 0 and not state.worker, "deferred setup must leave no queued executions")
api.nvim_win_set_cursor(0, { state.spans[1].source + 1, 0 })
notebook.run_advance()
assert(
    api.nvim_win_get_cursor(0)[1] == state.spans[1].source + 1,
    "setup prompts must not advance past an unexecuted cell"
)
notebook.pick_kernel()
ready = true
vim.cmd.NotebookRunAbove()
assert(starts == 0, "no kernel needed above the first cell")
api.nvim_win_set_cursor(0, { state.spans[2].source + 1, 0 })
vim.cmd.NotebookRunAbove()
assert(#state.queue == 1 and state.queue[1].cell == 1, "above must exclude the current cell")
vim.cmd.NotebookRunBelow()
assert(#state.queue == 2 and state.queue[2].cell == 2, "below must include the current cell")
api.nvim_win_set_cursor(0, { state.spans[1].source + 1, 0 })
notebook.run_all()
assert(starts == 1 and #state.queue == 2)
receive({ event = "ready" })
assert(state.active.cell == 1 and #state.queue == 1)
notebook.run_all()
notebook.run_all()
assert(
    #state.queue == 2 and state.states[1] == "running",
    "repeated run commands must not duplicate pending work or hide running state"
)
local first = state.active.id
receive({ event = "done", id = first, content = { status = "ok" } })
assert(state.active.cell == 2)
notebook.interrupt()
assert(#state.queue == 0 and sent[#sent].op == "interrupt")
receive({ event = "fatal", message = "kernel disappeared" })
assert(state.execution_history[1].outcome == "kernel error")
assert(state.execution_history[2].outcome == "ok" and state.execution_history[2].elapsed >= 0)
local select = vim.ui.select
vim.ui.select = function(items, opts, callback)
    assert(opts.format_item(items[2]):find("Cell 1", 1, true))
    callback(items[2])
end
vim.cmd.NotebookHistory()
assert(api.nvim_win_get_cursor(0)[1] == state.spans[1].start + 1)
vim.ui.select = select
assert(state.failed and state.last_error == "kernel disappeared")
assert(notebook.info():find("State: failed", 1, true) and notebook.info():find("kernel disappeared", 1, true))
notebook.run()
assert(starts == 2 and not state.last_error, "a new kernel clears the previous failure")
notebook.stop()
local complete, checks = nil, 0
notebook.setup({
    prepare_start = function(_, done)
        checks = checks + 1
        complete = done
    end,
})
notebook.run_all()
notebook.run_all()
assert(checks == 1 and #state.queue == 2 and starts == 2, "queued runs share one probe")
notebook.stop()
assert(not complete(true) and starts == 2, "stop invalidates an outstanding probe")
notebook.run_all()
assert(complete(false) and #state.queue == 0 and starts == 2, "failed probe clears queued work")
notebook.run_all()
assert(complete(true) and starts == 3 and #state.queue == 2, "successful probe resumes queued execution")
assert(not complete(true) and starts == 3, "a callback can only launch one kernel")
notebook.stop()
notebook.run_all()
api.nvim_buf_delete(buf, { force = true })
assert(not complete(true) and starts == 3, "closing the notebook invalidates its probe")
vim.fn.delete(path)
print "PASS: setup gating, run-and-advance focus, queue deduplication, interrupts, failure diagnostics, and retry"
