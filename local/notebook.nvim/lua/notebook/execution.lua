-- Kernel lifecycle and the cell execution queue.
local M = {}
local api = vim.api
local cells = require "notebook.cells"
local document = require "notebook.document"
local editing = require "notebook.editing"
local intelligence = require "notebook.intelligence"
local kernel = require "notebook.kernel"
local output = require "notebook.output"
local session = require "notebook.session"
local status = require "notebook.status"
local sessions = session.sessions
local options = session.options
local kernel_changed = session.kernel_changed
local notify = session.notify
local current = session.current
local selected = session.selected
local refresh = session.refresh
local redraw = session.redraw
local edits_saved = session.edits_saved
local focus = session.focus
local commit_editor = require("notebook.cell_editor").commit_editor
local sequence = 0
local dispatch

local function cancel_queue(state)
    state.preparing = nil
    for _, item in ipairs(state.queue) do
        if not state.active or state.active.cell ~= item.cell then
            state.states[item.cell] = "queue cancelled"
        end
    end
    state.queue = {}
end

local function finish(state, outcome)
    local item = state.active
    local cell = state.doc.data.cells[item.cell]
    status.finish(state, item.cell)
    state.execution_history = state.execution_history or {}
    table.insert(state.execution_history, 1, {
        -- Deleted cells can hold large images. History must not retain their outputs.
        ref = setmetatable({ cell }, { __mode = "v" }),
        index = item.cell,
        outcome = outcome,
        elapsed = state.execution[cell].elapsed or 0,
        preview = vim.fn.strcharpart(item.code:match "[^\n]+" or "", 0, 100),
    })
    state.execution_history[51] = nil
end

local function fail(state, message)
    if state.failed then
        return
    end
    state.failed = true
    state.last_error = tostring(message)
    cancel_queue(state)
    if state.active then
        finish(state, "kernel error")
        state.states[state.active.cell] = "kernel error"
    end
    state.active, state.ready = nil, false
    kernel_changed(state)
    notify(message, vim.log.levels.ERROR)
    redraw(state)
end

local function launch(state, name, kernel_name, interpreter)
    state.ready, state.failed = false, false
    state.last_error = nil
    state.output_routes = {}
    if state.worker and state.worker.closed then
        status.invalidate(state, "previous kernel · rerun")
    end
    if name then
        state.explicit_kernel = true
    end
    state.kernel_name = kernel_name
    local worker
    worker = kernel.start({
        python = options.python,
        kernel = state.kernel_name,
        kernel_python = interpreter,
        cwd = vim.fs.dirname(state.doc.path),
        timeout = options.kernel_timeout,
    }, function(event)
        if sessions[state.buf] ~= state or state.worker ~= worker then
            return
        end
        if event.event == "intelligence" then
            return intelligence.receive(state, event)
        elseif event.event == "ready" then
            state.ready = true
            state.kernel_language = event.language or state.kernel_language
            state.kernel_pid = event.pid
            state.kernel_python = event.python
            kernel_changed(state)
            dispatch(state)
        elseif event.event == "fatal" then
            fail(state, event.message)
            kernel.stop(worker)
        elseif event.event == "error" then
            fail(state, event.message)
            kernel.stop(worker)
        elseif event.event == "message" and (not state.active or event.id ~= state.active.id) then
            local route = (state.output_routes or {})[event.id]
            local index = route and cells.index(state.doc, route.cell)
            if index and route.cell.outputs == route.outputs and document.text(route.cell.source) == route.code then
                if output.apply(state.doc, index, event.type, event.content) then
                    route.outputs = route.cell.outputs
                    if event.type == "error" then
                        state.states[index] = "error"
                    end
                    if state.recovery then
                        state.recovery:changed()
                    end
                end
            end
        elseif state.active and event.id == state.active.id then
            local item = state.active
            local unchanged = document.text(state.doc.data.cells[item.cell].source) == item.code
            if event.event == "message" and unchanged then
                if event.type == "error" then
                    item.error = true
                end
                output.apply(state.doc, item.cell, event.type, event.content)
                local route = state.output_routes[item.id]
                if route then
                    route.outputs = route.cell.outputs
                end
                if state.recovery then
                    state.recovery:changed()
                end
            elseif event.event == "done" or event.event == "cancelled" then
                local reply = event.content or {}
                if reply.status == "error" or reply.status == "aborted" then
                    if unchanged and not item.error then
                        output.apply(state.doc, item.cell, "error", {
                            ename = reply.ename or "ExecutionAborted",
                            evalue = reply.evalue or "Kernel aborted execution",
                            traceback = reply.traceback or {},
                        })
                    end
                    item.error = true
                end
                if unchanged and reply.execution_count ~= nil then
                    output.apply(state.doc, item.cell, "execute_input", { execution_count = reply.execution_count })
                end
                if unchanged and state.recovery then
                    state.recovery:changed()
                end
                finish(state, event.event == "cancelled" and "cancelled" or item.error and "error" or "ok")
                state.states[item.cell] = unchanged and (item.error and "error" or nil) or "source changed"
                state.active = nil
                if item.error then
                    cancel_queue(state)
                end
                dispatch(state)
            end
        end
        redraw(state)
    end, function(code, stderr, expected)
        if sessions[state.buf] ~= state or state.worker ~= worker then
            return
        end
        state.ready = false
        status.stop(state)
        kernel_changed(state)
        if not expected then
            fail(state, "Kernel bridge exited (" .. code .. "): " .. stderr)
        end
    end)
    state.worker = worker
    kernel_changed(state)
end

-- A deferred check belongs to one document and can be cancelled by stop or reload.
local function prepare(state, context, proceed)
    if options.before_start and options.before_start(context) == false then
        return false
    end
    if not options.prepare_start then
        proceed()
        return true
    end
    local request = { doc = state.doc, discovery = not context.kernel }
    state.preparing = request
    local accepted
    local function complete(ready)
        if sessions[state.buf] ~= state or state.doc ~= request.doc or state.preparing ~= request then
            return false
        end
        state.preparing = nil
        accepted = ready
        if not ready then
            cancel_queue(state)
            refresh(state)
        else
            local ok, err = pcall(proceed)
            if not ok then
                accepted = false
                fail(state, err)
            elseif request.advance then
                request.advance()
            end
        end
        return true
    end
    local ok, err = pcall(options.prepare_start, context, complete)
    if not ok then
        state.preparing = nil
        error(err)
    end
    return accepted ~= false
end

local function start(state, name)
    if state.preparing then
        if not state.preparing.discovery then
            return
        end
        state.preparing = nil
    end
    if state.worker and not state.worker.closed then
        return
    end
    local kernel_name = name or state.kernel_name or document.kernel(state.doc)
    local explicit = name or state.explicit_kernel
    local interpreter = state.selected_python
    if not interpreter and not explicit and options.kernel_python ~= false then
        if type(options.kernel_python) == "function" then
            interpreter = options.kernel_python(state.doc.path)
        else
            interpreter = options.kernel_python or kernel.project_python(state.doc.path)
        end
    end
    return prepare(state, {
        path = state.doc.path,
        kernel = kernel_name,
        language = document.language(state.doc),
        kernel_python = interpreter,
    }, function()
        launch(state, name, kernel_name, interpreter)
    end)
end

function dispatch(state)
    if state.active or not state.ready or #state.queue == 0 then
        return
    end
    local item = table.remove(state.queue, 1)
    if document.text(state.doc.data.cells[item.cell].source) ~= item.code then
        state.states[item.cell] = "source changed"
        return dispatch(state)
    end
    state.active = item
    state.states[item.cell] = "running"
    status.begin(state, item.cell, redraw)
    output.clear(state.doc, item.cell)
    state.output_routes = state.output_routes or {}
    state.output_routes[item.id] = {
        cell = state.doc.data.cells[item.cell],
        code = item.code,
        outputs = state.doc.data.cells[item.cell].outputs,
    }
    if state.recovery then
        state.recovery:changed()
    end
    kernel.send(state.worker, { op = "execute", id = item.id, code = item.code })
end

local function enqueue(state, indexes)
    edits_saved(state)
    local added, queued = false, {}
    for _, item in ipairs(state.queue) do
        queued[item.cell] = true
    end
    local already_queued = false
    for _, index in ipairs(indexes) do
        local cell = state.doc.data.cells[index]
        if queued[index] then
            already_queued = true
        elseif cell and cell.cell_type == "code" and document.text(cell.source):match "%S" then
            sequence = sequence + 1
            state.queue[#state.queue + 1] = { id = tostring(sequence), cell = index, code = document.text(cell.source) }
            queued[index] = true
            if not state.active or state.active.cell ~= index then
                state.states[index] = "queued"
            end
            added = true
        end
    end
    if not added then
        return notify(already_queued and "Cell is already queued" or "Select a nonempty code cell to execute")
    end
    local ok, err = pcall(start, state)
    if ok and err == false then
        cancel_queue(state)
        refresh(state)
        return false
    end
    if not ok then
        cancel_queue(state)
        error(err)
    end
    dispatch(state)
    refresh(state)
    return true
end

function M.run()
    local state = current()
    enqueue(state, { selected(state) })
end

function M.run_all()
    local state = current()
    return enqueue(state, vim.fn.range(1, #state.doc.data.cells))
end

function M.run_above()
    local state = current()
    local index = assert(selected(state), "Select a cell first")
    return enqueue(state, vim.fn.range(1, index - 1))
end

function M.run_below()
    local state = current()
    local index = assert(selected(state), "Select a cell first")
    return enqueue(state, vim.fn.range(index, #state.doc.data.cells))
end

function M.start(name)
    local state = current()
    if name and name ~= "" and name ~= state.kernel_name and state.worker and not state.worker.closed then
        error "Stop the existing kernel with :NotebookStop before selecting another"
    end
    if name and name ~= "" and (not state.worker or state.worker.closed) then
        state.selected_python = nil
    end
    start(state, name ~= "" and name or nil)
end

local function discover(state)
    local doc, original_worker = state.doc, state.worker
    kernel.discover(options.python, vim.fs.dirname(doc.path), function(specs, err)
        if sessions[state.buf] ~= state or state.doc ~= doc then
            return
        end
        if not specs then
            return notify("Could not list Jupyter kernels: " .. err, vim.log.levels.WARN)
        end
        local choices = {}
        for name, entry in pairs(specs) do
            choices[#choices + 1] = {
                name = name,
                label = entry.spec.display_name,
                executable = entry.interpreter,
                check_python = vim.tbl_contains(entry.spec.argv, "ipykernel_launcher"),
            }
        end
        table.sort(choices, function(a, b)
            return a.name < b.name
        end)
        local python = kernel.project_python(doc.path)
        if python and specs.python3 and specs.python3.spec.language:lower() == "python" then
            table.insert(
                choices,
                1,
                { name = "python3", label = "Project Python", executable = python, python = python }
            )
        end
        vim.ui.select(choices, {
            prompt = "Notebook kernel",
            format_item = function(item)
                local project_hint = python
                        and item.check_python
                        and item.executable ~= python
                        and " · outside project venv"
                    or ""
                return ("%s [%s] · %s%s"):format(item.label, item.name, item.executable, project_hint)
            end,
        }, function(item)
            if not item or sessions[state.buf] ~= state or state.doc ~= doc then
                return
            end
            local function select_kernel()
                if
                    sessions[state.buf] ~= state
                    or state.doc ~= doc
                    or state.worker ~= original_worker
                    or state.active
                    or #state.queue > 0
                then
                    return notify(
                        "Notebook changed or started executing; reopen the kernel picker",
                        vim.log.levels.WARN
                    )
                end
                if state.ready and state.kernel_name == item.name and state.kernel_python == item.executable then
                    return
                end
                kernel.stop(state.worker)
                state.kernel_python = nil
                state.selected_python = item.python
                local ok, failure = pcall(start, state, item.name)
                if not ok then
                    fail(state, failure)
                end
            end
            local check_python = item.python or (item.check_python and item.executable)
            if check_python and vim.fn.executable(check_python) ~= 1 then
                return notify("Kernel executable is unavailable: " .. check_python, vim.log.levels.WARN)
            end
            if check_python then
                vim.system(
                    { check_python, "-c", "import ipykernel" },
                    { text = true, timeout = 5000 },
                    vim.schedule_wrap(function(result)
                        if result.code == 0 then
                            select_kernel()
                        else
                            notify(
                                "Install ipykernel in " .. check_python .. " before selecting it",
                                vim.log.levels.WARN
                            )
                        end
                    end)
                )
            else
                select_kernel()
            end
        end)
    end)
end

function M.pick_kernel()
    local state = current()
    assert(not state.active and #state.queue == 0, "Wait for execution to finish before switching kernels")
    if not state.preparing then
        prepare(state, { path = state.doc.path }, function()
            discover(state)
        end)
    end
end

function M.interrupt()
    local state = current()
    cancel_queue(state)
    if state.worker and not state.worker.closed and state.active then
        kernel.send(state.worker, { op = "interrupt" })
    end
    redraw(state)
end

function M.restart()
    local state = current()
    state.output_routes = {}
    status.invalidate(state, "kernel restarted · rerun")
    cancel_queue(state)
    if not state.worker or state.worker.closed then
        return start(state)
    end
    if state.active then
        finish(state, "cancelled")
        state.states[state.active.cell] = "cancelled"
    end
    state.active, state.ready = nil, false
    status.stop(state)
    kernel.send(state.worker, { op = "restart" })
    redraw(state)
end

function M.stop()
    local state = current()
    state.output_routes = {}
    cancel_queue(state)
    if state.active then
        finish(state, "cancelled")
        state.states[state.active.cell] = "cancelled"
    end
    state.active, state.ready = nil, false
    kernel.stop(state.worker)
    status.stop(state)
    kernel_changed(state)
    redraw(state)
end

function M.run_advance()
    local state = current()
    local buf = api.nvim_get_current_buf()
    if editing.cell(state, buf) and vim.bo[buf].modified then
        commit_editor(state, buf)
    end
    edits_saved(state)
    local index = selected(state)
    if not index then
        return
    end
    local cell = state.doc.data.cells[index]
    if cell.cell_type == "code" and document.text(cell.source):match "%S" then
        if not enqueue(state, { index }) then
            return
        end
    end
    -- Only advance after setup succeeds, without moving a user who navigated away.
    if state.preparing then
        local win, cursor = api.nvim_get_current_win(), api.nvim_win_get_cursor(0)
        state.preparing.advance = function()
            if
                api.nvim_get_current_win() == win
                and api.nvim_get_current_buf() == buf
                and vim.deep_equal(api.nvim_win_get_cursor(0), cursor)
                and selected(state) == index
            then
                focus(state, math.min(#state.doc.data.cells, index + 1))
            end
        end
        return
    end
    focus(state, math.min(#state.doc.data.cells, index + 1))
end

M.cancel_queue = cancel_queue

return M
