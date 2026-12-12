local M = {}
local api = vim.api
local cells = require "notebook.cells"
local document = require "notebook.document"
local editing = require "notebook.editing"
local images = require "notebook.images"
local intelligence = require "notebook.intelligence"
local kernel = require "notebook.kernel"
local outline = require "notebook.outline"
local output = require "notebook.output"
local recovery = require "notebook.recovery"
local render = require "notebook.render"
local status = require "notebook.status"
local tables = require "notebook.tables"
local sessions = {}
local options = {}
local sequence = 0
local attach_keys
local focus
local commit_editor
local open_editor

local function kernel_changed(state)
    api.nvim_exec_autocmds("User", { pattern = "NotebookKernelChanged", modeline = false, data = { buf = state.buf } })
end

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, { title = "Notebook" })
end

local function current()
    local buf = api.nvim_get_current_buf()
    local view = vim.b[buf].notebook_view or buf
    return assert(sessions[view], "Open a notebook with :NotebookOpen first")
end

local function selected(state)
    local edit = vim.b.notebook_cell
    if edit then
        return edit
    end
    return render.cell_at(state.spans, api.nvim_win_get_cursor(0)[1] - 1)
end

local function refresh(state)
    if sessions[state.buf] ~= state or not api.nvim_buf_is_valid(state.buf) then
        return
    end
    local present, forgotten = {}, {}
    for _, cell in ipairs(state.doc.data.cells) do
        present[cell] = true
    end
    for id, route in pairs(state.output_routes or {}) do
        if
            not present[route.cell]
            or route.cell.outputs ~= route.outputs
            or document.text(route.cell.source) ~= route.code
        then
            state.output_routes[id] = nil
            forgotten[#forgotten + 1] = id
        end
    end
    if #forgotten > 0 and state.worker and not state.worker.closed then
        kernel.send(state.worker, { op = "forget", ids = forgotten })
    end
    local closed_sections = outline.capture_windows(state)
    local positions = {}
    for _, win in ipairs(vim.fn.win_findbuf(state.buf)) do
        local cursor = api.nvim_win_get_cursor(win)
        local index = render.cell_at(state.spans or {}, cursor[1] - 1)
        positions[win] = {
            index = index,
            cell = state.rendered_cells and state.rendered_cells[index],
            offset = index and cursor[1] - 1 - state.spans[index].start or 0,
            col = cursor[2],
        }
    end
    local lines, spans, placements, highlights, found =
        render.build(state.doc, status.labels(state), options, state.output_views)
    vim.bo[state.buf].modifiable = true
    render.apply(state.buf, lines)
    render.decorate(state.buf, highlights)
    vim.bo[state.buf].modifiable = false
    vim.bo[state.buf].modified = state.doc.dirty
    state.spans, state.tables = spans, found
    state.rendered_cells = vim.list_extend({}, state.doc.data.cells)
    images.update(state.buf, placements)
    for win, position in pairs(positions) do
        local index = position.cell and cells.index(state.doc, position.cell) or position.index
        index = index and math.min(index, #spans)
        if api.nvim_win_is_valid(win) and index and spans[index] then
            local span = spans[index]
            local row = math.min(span.finish, span.start + position.offset)
            api.nvim_win_set_cursor(win, { row + 1, math.min(position.col, #lines[row + 1]) })
        end
    end
    if options.on_refresh then
        options.on_refresh(state)
    end
    local _, sections_changed = outline.update(state)
    if sections_changed then
        for win, sections in pairs(closed_sections) do
            if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == state.buf then
                outline.restore(state, sections, win)
            end
        end
    end
    status.highlight(state, api.nvim_get_current_buf() == state.buf and selected(state) or state.focused)
end

local function close_inspectors(state)
    for _, buf in ipairs(vim.tbl_keys(state.inspectors)) do
        if api.nvim_buf_is_valid(buf) then
            pcall(api.nvim_buf_delete, buf, { force = true })
        end
    end
end

local function redraw(state)
    if state.redraw then
        return
    end
    state.redraw = true
    vim.defer_fn(function()
        state.redraw = false
        if sessions[state.buf] == state then
            refresh(state)
        end
    end, 30)
end

local function cancel_queue(state)
    for _, item in ipairs(state.queue) do
        if not state.active or state.active.cell ~= item.cell then
            state.states[item.cell] = "queue cancelled"
        end
    end
    state.queue = {}
end

local function fail(state, message)
    if state.failed then
        return
    end
    state.failed = true
    state.last_error = tostring(message)
    cancel_queue(state)
    if state.active then
        status.finish(state, state.active.cell)
        state.states[state.active.cell] = "kernel error"
    end
    state.active, state.ready = nil, false
    kernel_changed(state)
    notify(message, vim.log.levels.ERROR)
    redraw(state)
end

local dispatch
local function start(state, name)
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
    if
        options.before_start
        and options.before_start({
                path = state.doc.path,
                kernel = kernel_name,
                language = document.language(state.doc),
                kernel_python = interpreter,
            })
            == false
    then
        return false
    end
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
                status.finish(state, item.cell)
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

dispatch = function(state)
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

local function edits_saved(state)
    for _, buf in pairs(state.edits) do
        assert(
            not api.nvim_buf_is_valid(buf) or not vim.bo[buf].modified,
            "Save cell edits with :write before running or saving"
        )
    end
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
    local indexes = {}
    for index in ipairs(state.doc.data.cells) do
        indexes[#indexes + 1] = index
    end
    enqueue(state, indexes)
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

function M.pick_kernel()
    local state = current()
    local doc, original_worker = state.doc, state.worker
    assert(not state.active and #state.queue == 0, "Wait for execution to finish before switching kernels")
    if options.before_start and options.before_start({ path = doc.path }) == false then
        return
    end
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
        status.finish(state, state.active.cell)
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
        status.finish(state, state.active.cell)
        state.states[state.active.cell] = "cancelled"
    end
    state.active, state.ready = nil, false
    kernel.stop(state.worker)
    status.stop(state)
    kernel_changed(state)
    redraw(state)
end

function M.save()
    local state = current()
    edits_saved(state)
    document.save(state.doc)
    if state.recovery then
        state.recovery:flush()
    end
    refresh(state)
    notify("Saved " .. state.doc.path)
end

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

focus = function(state, index)
    local win = vim.fn.bufwinid(state.buf)
    if win > 0 then
        api.nvim_set_current_win(win)
    else
        api.nvim_set_current_buf(state.buf)
    end
    if state.spans[index] then
        api.nvim_win_set_cursor(0, { state.spans[index].start + 1, 0 })
    end
    status.highlight(state, index)
end

local function synchronize(state, before, changed)
    close_inspectors(state)
    editing.sync(state, before, changed)
    state.generation = state.generation + 1
    local first
    for cell, previous in pairs(changed or {}) do
        local index = cells.index(state.doc, cell)
        if index and (cell.cell_type == "code" or previous.cell_type == "code") then
            first = math.min(first or index, index)
        end
    end
    if first then
        status.changed(state, first)
    end
    if state.recovery then
        state.recovery:changed()
    end
end

commit_editor = function(state, buf)
    local cell = assert(state.editor_cells[buf], "This cell editor is no longer attached")
    local index = assert(cells.index(state.doc, cell), "Cell was removed from the notebook")
    local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    local _, before, changed = cells.apply(state.history, "source", index, { source = text })
    vim.bo[buf].modified = false
    if before then
        synchronize(state, before, changed)
    end
    refresh(state)
end

local function idle_edit(state)
    edits_saved(state)
    assert(
        not state.active and #state.queue == 0,
        "Wait for execution to finish or stop the kernel before changing cells"
    )
end

function M.cell_action(operation, args)
    local state = current()
    idle_edit(state)
    local index = selected(state) or 1
    if operation == "split" and not args then
        assert(
            api.nvim_get_current_buf() == state.buf or editing.cell(state, api.nvim_get_current_buf()),
            "Move to the cell source before splitting"
        )
        local line, col = editing.source_position(state, index)
        args = { line = line, col = col }
    end
    local at, before, changed = cells.apply(state.history, operation, index, args)
    if not at then
        return
    end
    synchronize(state, before, changed)
    refresh(state)
    focus(state, at)
    return at
end

local function history_travel(direction)
    local state = current()
    idle_edit(state)
    local index, before, changed = cells[direction](state.history)
    synchronize(state, before, changed)
    refresh(state)
    focus(state, index)
end

function M.undo()
    history_travel "undo"
end
function M.redo()
    history_travel "redo"
end

function M.apply_edits()
    local state = current()
    for _, buf in ipairs(vim.tbl_values(state.edits)) do
        if api.nvim_buf_is_valid(buf) and vim.bo[buf].modified then
            commit_editor(state, buf)
        end
    end
    notify "Cell edits applied; :NotebookSave writes the notebook file"
end

function M.actions(group)
    local state = current()
    local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
    local cursor, index = api.nvim_win_get_cursor(win), selected(state)
    local offset = index and buf == state.buf and cursor[1] - 1 - state.spans[index].start or nil
    local generation, doc = state.generation, state.doc
    local entries = require("notebook.actions").list(M, state, index)
    if group then
        entries = vim.tbl_filter(function(entry)
            return entry.group == group
        end, entries)
    end
    assert(#entries > 0, "No actions available; apply cell edits and wait for execution to finish")
    vim.ui.select(entries, {
        prompt = group == "type" and "Notebook cell type" or "Notebook actions",
        format_item = function(entry)
            return entry.label .. "  ·  " .. entry.key
        end,
    }, function(entry)
        if not entry then
            return
        end
        local ok, err = pcall(function()
            assert(
                sessions[state.buf] == state and state.doc == doc and state.generation == generation,
                "Notebook changed; reopen the action picker"
            )
            assert(
                api.nvim_win_is_valid(win) and api.nvim_buf_is_valid(buf) and api.nvim_win_get_buf(win) == buf,
                "Notebook window changed; reopen the action picker"
            )
            api.nvim_set_current_win(win)
            if offset and state.spans[index] then
                cursor[1] = math.min(state.spans[index].finish, state.spans[index].start + offset) + 1
            end
            cursor[1] = math.min(cursor[1], api.nvim_buf_line_count(buf))
            cursor[2] = math.min(cursor[2], #api.nvim_buf_get_lines(buf, cursor[1] - 1, cursor[1], false)[1])
            api.nvim_win_set_cursor(win, cursor)
            entry.run()
        end)
        if not ok then
            notify(err, vim.log.levels.ERROR)
        end
    end)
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
    -- Advance immediately; execution never steals focus when it completes.
    focus(state, math.min(#state.doc.data.cells, index + 1))
end

open_editor = function(state, index, show)
    local cell = state.doc.data.cells[index]
    local existing = state.edits[index]
    if existing and api.nvim_buf_is_valid(existing) then
        if not show then
            return existing
        end
        local win = vim.fn.bufwinid(existing)
        if win > 0 then
            api.nvim_set_current_win(win)
        else
            vim.cmd.sbuffer(existing)
        end
        return existing
    end
    local buf = api.nvim_create_buf(true, false)
    state.edits[index] = buf
    state.editor_cells[buf] = cell
    vim.bo[buf].buftype = "acwrite"
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].swapfile = false
    vim.b[buf].notebook_view, vim.b[buf].notebook_cell = state.buf, index
    api.nvim_buf_set_name(buf, "notebook-cell://" .. state.buf .. "/" .. buf)
    api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(document.text(cell.source), "\n", { plain = true }))
    vim.bo[buf].modified = false
    api.nvim_create_autocmd("BufWriteCmd", {
        buffer = buf,
        callback = function()
            local ok, err = pcall(function()
                assert(sessions[state.buf] == state, "Notebook view was closed; reopen it before saving this cell")
                commit_editor(state, buf)
                notify "Cell updated; :NotebookSave writes the notebook file"
            end)
            if not ok then
                notify(err, vim.log.levels.ERROR)
            end
        end,
    })
    api.nvim_create_autocmd("BufWipeout", {
        buffer = buf,
        once = true,
        callback = function()
            state.editor_cells[buf] = nil
        end,
    })
    if show then
        vim.cmd "belowright split"
        api.nvim_win_set_buf(0, buf)
    end
    vim.bo[buf].filetype = cell.cell_type == "markdown" and "notebook"
        or cell.cell_type == "code" and document.language(state.doc)
        or "text"
    attach_keys(buf)
    if state.recovery then
        state.recovery:watch(buf)
    end
    return buf
end

function M.edit()
    local state = current()
    return open_editor(state, assert(selected(state), "Notebook has no cells"), true)
end

function M.edit_at(buf, index)
    local state = assert(sessions[buf], "Notebook view was closed")
    return open_editor(state, index, true)
end

function M.state(buf)
    buf = buf or api.nvim_get_current_buf()
    return api.nvim_buf_is_valid(buf) and sessions[vim.b[buf].notebook_view or buf] or nil
end

function M.info()
    local state = current()
    local text = table.concat({
        "Notebook: " .. state.doc.path,
        "Kernel: " .. (state.kernel_name or document.kernel(state.doc)),
        "Kernel Python: " .. (state.kernel_python or kernel.project_python(state.doc.path) or "kernelspec default"),
        "Bridge Python: " .. (state.worker and state.worker.python or "not started"),
        "State: "
            .. (
                state.failed and "failed"
                or state.active and "running"
                or state.ready and "ready"
                or state.worker and not state.worker.closed and "starting"
                or "stopped"
            ),
        "Queued cells: " .. #state.queue,
        "Images: " .. images.info(state.buf),
        state.last_error and ("Last error: " .. state.last_error) or nil,
    }, "\n")
    notify(text)
    return text
end

function M.image()
    local state = current()
    local cell = selected(state)
    local row = cell and state.spans[cell].source + 1 or 1
    images.open(state.buf, row)
end

local function cell_output(state)
    local index = assert(selected(state), "Notebook has no cells")
    local cell = state.doc.data.cells[index]
    assert(cell.cell_type == "code", "Select a code cell with output")
    state.output_views[index] = state.output_views[index] or {}
    return index, cell, state.output_views[index]
end

function M.toggle_output(all)
    local state = current()
    if all then
        local collapse = false
        for index, cell in ipairs(state.doc.data.cells) do
            if cell.cell_type == "code" and #cell.outputs > 0 and not (state.output_views[index] or {}).collapsed then
                collapse = true
                break
            end
        end
        for index, cell in ipairs(state.doc.data.cells) do
            if cell.cell_type == "code" then
                state.output_views[index] = state.output_views[index] or {}
                state.output_views[index].collapsed = collapse
            end
        end
    else
        local _, _, view = cell_output(state)
        view.collapsed = not view.collapsed
    end
    refresh(state)
    if state.recovery then
        state.recovery:view_changed()
    end
end

-- nil toggles from the mapping; commands explicitly expand or restore limits.
function M.expand_output(expand)
    local state = current()
    local _, _, view = cell_output(state)
    if expand == nil then
        expand = not view.expanded
    end
    view.expanded, view.collapsed = expand, false
    refresh(state)
    if state.recovery then
        state.recovery:view_changed()
    end
end

function M.clear_output()
    local state = current()
    local index = cell_output(state)
    idle_edit(state)
    local _, before, changed = cells.apply(state.history, "clear", index)
    if before then
        close_inspectors(state)
        editing.sync(state, before, changed)
    end
    refresh(state)
    if state.recovery then
        state.recovery:changed()
    end
    notify "Cell output cleared; :NotebookSave writes the notebook file"
end

local function inspect_table(state, index, entry)
    assert(sessions[state.buf] == state, "Notebook view was closed")
    local text = tables.format(entry.data)
    local buf = api.nvim_create_buf(false, true)
    state.inspectors[buf] = true
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.b[buf].notebook_view, vim.b[buf].notebook_cell = state.buf, index
    api.nvim_buf_set_lines(buf, 0, -1, false, text)
    vim.bo[buf].modifiable, vim.bo[buf].readonly = false, true
    vim.bo[buf].filetype = "text"
    api.nvim_create_autocmd("BufWipeout", {
        buffer = buf,
        once = true,
        callback = function()
            state.inspectors[buf] = nil
        end,
    })
    vim.cmd "botright split"
    api.nvim_win_set_buf(0, buf)
    vim.wo.wrap, vim.wo.linebreak = false, false
    vim.wo.foldmethod = "manual"
    vim.wo.number, vim.wo.relativenumber, vim.wo.spell = false, false, false
    vim.wo.signcolumn = "no"
    vim.wo.cursorline = true
    vim.wo.winbar = ("Table · Cell %d · %d rows × %d columns · q close · zH/zL scroll"):format(
        index,
        #entry.data.rows,
        #entry.data.headers
    )
    attach_keys(buf)
    vim.keymap.set("n", "q", function()
        if #api.nvim_tabpage_list_wins(0) > 1 then
            vim.cmd.close()
        else
            api.nvim_buf_delete(buf, { force = true })
        end
    end, { buffer = buf, silent = true, desc = "Close notebook table" })
    return buf
end

function M.table_view(number)
    local state = current()
    local index, cell = cell_output(state)
    local found = tables.from_cell(cell)
    assert(#found > 0, "This cell has no saved HTML tables")
    if number then
        return inspect_table(state, index, assert(found[number], "Table number is out of range"))
    end
    if api.nvim_get_current_buf() == state.buf then
        local row = api.nvim_win_get_cursor(0)[1]
        for _, entry in ipairs(state.tables or {}) do
            if entry.cell == index and row >= entry.row and row <= entry.finish then
                return inspect_table(state, index, entry)
            end
        end
    end
    if #found == 1 then
        return inspect_table(state, index, found[1])
    end
    local requested_doc = state.doc
    vim.ui.select(found, {
        prompt = "Notebook table",
        format_item = function(entry)
            return ("Output %d · table %d · %d rows × %d columns"):format(
                entry.output,
                entry.number,
                #entry.data.rows,
                #entry.data.headers
            )
        end,
    }, function(entry)
        if entry and sessions[state.buf] == state and state.doc == requested_doc then
            inspect_table(state, index, entry)
        end
    end)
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

local function restore_preferences(state, preferences)
    if type(preferences) ~= "table" then
        return
    end
    for _, view in ipairs(type(preferences.outputs) == "table" and preferences.outputs or {}) do
        local index = type(view) == "table" and cells.resolve(state.doc, view.cell)
        if index then
            state.output_views[index] = { collapsed = view.collapsed == true, expanded = view.expanded == true }
        end
    end
end

local function restore_position(state, preferences)
    if type(preferences) ~= "table" then
        return
    end
    local cursor = preferences.cursor
    if type(cursor) == "table" then
        local index = cells.resolve(state.doc, cursor.cell)
        if index and state.spans[index] then
            if cursor.editing then
                open_editor(state, index, true)
                local row = math.max(1, math.min(api.nvim_buf_line_count(0), math.floor(tonumber(cursor.line) or 1)))
                local line = api.nvim_get_current_line()
                line = api.nvim_buf_get_lines(0, row - 1, row, false)[1]
                api.nvim_win_set_cursor(0, { row, math.max(0, math.min(#line, math.floor(tonumber(cursor.col) or 0))) })
            else
                local span = state.spans[index]
                local row =
                    math.max(span.start, math.min(span.finish, span.start + math.floor(tonumber(cursor.offset) or 0)))
                local line = api.nvim_buf_get_lines(state.buf, row, row + 1, false)[1]
                api.nvim_win_set_cursor(
                    0,
                    { row + 1, math.max(0, math.min(#line, math.floor(tonumber(cursor.col) or 0))) }
                )
            end
        end
    end
    outline.restore(state, type(preferences.sections) == "table" and preferences.sections or {})
end

local function hydrate_drafts(state, drafts)
    for _, draft in ipairs(drafts or {}) do
        local buf = open_editor(state, draft.index, false)
        api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(draft.source, "\n", { plain = true }))
        vim.bo[buf].modified = true
    end
end

local function rebind(state, data)
    local replacements = {}
    for index, old in ipairs(state.doc.data.cells) do
        local ref = cells.reference(state.doc, index)
        local at = cells.resolve({ data = data }, ref)
        if at then
            replacements[index] = data.cells[at]
        end
    end
    state.doc.data = data
    document.check_dirty(state.doc)
    state.states, state.queue, state.output_views = {}, {}, {}
    state.history = cells.history(state.doc)
    state.execution = setmetatable({}, { __mode = "k" })
    state.generation = state.generation + 1
    editing.sync(state, replacements, {})
end

local function apply_recovery(state, record)
    idle_edit(state)
    assert(
        not state.doc.dirty,
        "Save current notebook changes before restoring another draft; use recovery comparison or export meanwhile"
    )
    local disk = document.load(state.doc.path, options.max_file_bytes)
    assert(
        record.base == disk.fingerprint or record.base_model == disk.saved_model,
        "Notebook changed on disk; compare or export the recovery draft"
    )
    local data, drafts = state.recovery:prepare(record)
    render.build({ data = data, path = state.doc.path }, {}, options)
    close_inspectors(state)
    kernel.stop(state.worker)
    status.stop(state)
    state.worker, state.active, state.ready = nil, nil, false
    state.doc.fingerprint, state.doc.saved_model = disk.fingerprint, disk.saved_model
    rebind(state, data)
    document.check_dirty(state.doc)
    status.invalidate(state, "recovered output · rerun")
    restore_preferences(state, record.view)
    refresh(state)
    hydrate_drafts(state, drafts)
    api.nvim_set_current_buf(state.buf)
    restore_position(state, record.view)
    state.recovery:consume(record)
    state.recovery:flush()
    kernel_changed(state)
    notify(("Recovered notebook changes and %d cell draft(s); nothing was executed"):format(#drafts))
end

local function candidate(state)
    assert(state.recovery, "Notebook recovery is disabled")
    if state.recovery_choice then
        return state.recovery_choice
    end
    for _, record in ipairs(state.recovery:candidates()) do
        if not record.live then
            return record
        end
    end
    error "No inactive recovery drafts available"
end

local function recovery_current()
    local owner = vim.b.notebook_recovery_owner
    if owner then
        return assert(sessions[owner], "Recovery's notebook view was closed")
    end
    return current()
end

function M.recover()
    local state = recovery_current()
    assert(state.recovery, "Notebook recovery is disabled")
    local candidates = vim.tbl_filter(function(record)
        return not record.live
    end, state.recovery:candidates())
    state.recovery_available = #candidates
    assert(#candidates > 0, "No inactive recovery drafts available")
    local function choose(record)
        if not record or sessions[state.buf] ~= state then
            return
        end
        state.recovery_choice = record
        if record.compatible and not state.doc.dirty and not state.active and #state.queue == 0 then
            local ok, err = pcall(apply_recovery, state, record)
            if ok then
                state.recovery_choice = nil
                state.recovery_available = #candidates - 1
                return
            end
            notify(err, vim.log.levels.WARN)
        end
        require("notebook.recovery_view").open(state, record)
        notify "Recovery comparison opened; :NotebookRecoveryExport saves the draft to a separate file"
    end
    if #candidates == 1 then
        return choose(candidates[1])
    end
    vim.ui.select(candidates, {
        prompt = "Notebook recovery drafts",
        format_item = function(record)
            return os.date("%Y-%m-%d %H:%M:%S", math.floor(record.time))
                .. (record.compatible and " · matching notebook" or " · notebook changed on disk")
        end,
    }, choose)
end

function M.recovery_diff()
    local state = recovery_current()
    local record = candidate(state)
    state.recovery_choice = record
    return require("notebook.recovery_view").open(state, record)
end

function M.recovery_export(path)
    local state = recovery_current()
    local record = candidate(state)
    if not path or path == "" then
        return vim.ui.input({
            prompt = "Export recovered notebook: ",
            default = state.doc.path:gsub("%.ipynb$", "") .. ".recovered.ipynb",
            completion = "file",
        }, function(value)
            if value and value ~= "" and sessions[state.buf] == state then
                local ok, result = pcall(state.recovery.export, state.recovery, record, value)
                notify(
                    ok and ("Recovery exported to " .. result) or result,
                    ok and vim.log.levels.INFO or vim.log.levels.ERROR
                )
            end
        end)
    end
    local result = state.recovery:export(record, path)
    notify("Recovery exported to " .. result)
    return result
end

function M.recovery_discard()
    local state = recovery_current()
    local record = candidate(state)
    assert(not record.live, "Another Neovim instance is still editing this recovery draft")
    state.recovery:discard(record)
    state.recovery_choice = nil
    state.recovery_available = #vim.tbl_filter(function(entry)
        return not entry.live
    end, state.recovery:candidates())
    notify "Recovery draft discarded"
end

local function guarded(callback)
    return function(...)
        local ok, result = pcall(callback, ...)
        if not ok then
            notify(result, vim.log.levels.ERROR)
        end
        return ok and result or nil
    end
end

attach_keys = function(buf)
    local function map(lhs, callback, desc)
        vim.keymap.set("n", lhs, guarded(callback), { buffer = buf, silent = true, desc = desc })
    end
    map("]c", function()
        M.jump(1)
    end, "Next notebook cell")
    map("[c", function()
        M.jump(-1)
    end, "Previous notebook cell")
    map("<leader>ce", M.edit, "Edit notebook cell")
    map("<leader>m?", M.actions, "Notebook actions")
    map("<leader>mn", M.outline, "Notebook outline")
    map("<leader>mu", M.undo, "Undo notebook edit")
    map("<leader>mU", M.redo, "Redo notebook edit")
    map("<leader>mca", function()
        M.cell_action("add", { above = true })
    end, "Insert notebook cell above")
    map("<leader>mcb", function()
        M.cell_action "add"
    end, "Insert notebook cell below")
    map("<leader>mcd", function()
        M.cell_action "delete"
    end, "Delete notebook cell")
    map("<leader>mcD", function()
        M.cell_action "duplicate"
    end, "Duplicate notebook cell")
    map("<leader>mck", function()
        M.cell_action("move", { direction = -1 })
    end, "Move notebook cell up")
    map("<leader>mcj", function()
        M.cell_action("move", { direction = 1 })
    end, "Move notebook cell down")
    map("<leader>mcs", function()
        M.cell_action "split"
    end, "Split notebook cell at cursor")
    map("<leader>mcm", function()
        M.cell_action "merge"
    end, "Merge with next notebook cell")
    map("<leader>mct", function()
        M.actions "type"
    end, "Change notebook cell type")
    map("<S-CR>", M.run_advance, "Run notebook cell and advance")
    if buf == vim.b[buf].notebook_view then
        map("<CR>", M.edit, "Edit notebook cell")
        map("u", M.undo, "Undo notebook edit")
        map("<C-r>", M.redo, "Redo notebook edit")
    elseif editing.cell(sessions[vim.b[buf].notebook_view], buf) then
        vim.keymap.set("i", "<S-CR>", function()
            local owner = sessions[vim.b[buf].notebook_view]
            if not owner then
                notify("Notebook view was closed; reopen it before running", vim.log.levels.ERROR)
                return
            end
            local doc, cell = owner.doc, owner.editor_cells[buf]
            local win = api.nvim_get_current_win()
            vim.cmd.stopinsert()
            vim.schedule(function()
                if sessions[owner.buf] ~= owner or owner.doc ~= doc or owner.editor_cells[buf] ~= cell then
                    return
                end
                if not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= buf then
                    return
                end
                api.nvim_set_current_win(win)
                local ok, err = pcall(M.run_advance)
                if not ok then
                    notify(err, vim.log.levels.ERROR)
                end
            end)
        end, { buffer = buf, silent = true, desc = "Apply cell, run and advance" })
    end
    map("<leader>mr", M.run, "Run current notebook cell")
    map("<leader>ma", M.run_all, "Run all notebook cells")
    map("<leader>mkp", M.pick_kernel, "Pick notebook kernel")
    map("<leader>mki", M.start, "Start notebook kernel")
    map("<leader>mkx", M.interrupt, "Interrupt notebook kernel")
    map("<leader>mkr", M.restart, "Restart notebook kernel")
    map("<leader>mks", M.stop, "Stop notebook kernel")
    map("<leader>moi", M.image, "Show notebook image")
    map("<leader>moo", M.toggle_output, "Toggle notebook cell output")
    map("<leader>moe", M.expand_output, "Toggle full notebook cell output")
    map("<leader>mot", M.table_view, "Inspect notebook table")
    map("<leader>moc", M.clear_output, "Clear notebook cell output")
    if buf ~= vim.b[buf].notebook_view then
        api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
            buffer = buf,
            callback = function()
                local owner = sessions[vim.b[buf].notebook_view]
                if owner then
                    status.highlight(owner, vim.b[buf].notebook_cell)
                end
            end,
        })
    end
    map("<F5>", M.run, "Run current cell (F5)")
    map("<F6>", M.run_all, "Run all cells (F6)")
    map("<F7>", function()
        M.jump(1)
    end, "Next cell (F7)")
    map("<F8>", function()
        M.jump(-1)
    end, "Previous cell (F8)")
end

function M.open(path, target, discard)
    assert(type(path) == "string" and path ~= "", "Provide a notebook path")
    local doc = document.load(path, options.max_file_bytes)
    for buf, state in pairs(sessions) do
        if state.doc.path == doc.path and api.nvim_buf_is_valid(buf) then
            if target == buf then
                -- A native :edit/:edit! read reloads the model as well as the view.
                if discard then
                    for _, edit in pairs(state.edits) do
                        if api.nvim_buf_is_valid(edit) then
                            vim.bo[edit].modified = false
                        end
                    end
                else
                    edits_saved(state)
                end
                if state.recovery then
                    state.recovery:abandon()
                end
                outline.clear(state.buf)
                close_inspectors(state)
                kernel.stop(state.worker)
                state.worker, state.active, state.ready = nil, nil, false
                status.stop(state)
                local replacements = {}
                for index, old_cell in ipairs(state.doc.data.cells) do
                    if old_cell.id then
                        for _, new_cell in ipairs(doc.data.cells) do
                            if old_cell.id == new_cell.id then
                                replacements[index] = new_cell
                                break
                            end
                        end
                    else
                        replacements[index] = doc.data.cells[index]
                    end
                end
                state.doc, state.states, state.queue, state.output_views = doc, {}, {}, {}
                state.history = cells.history(doc)
                state.execution = setmetatable({}, { __mode = "k" })
                state.generation = state.generation + 1
                editing.sync(state, replacements, {})
                state.recovery = recovery.attach(state, options)
                state.pending_preferences = state.recovery and state.recovery:preferences()
                restore_preferences(state, state.pending_preferences)
                if state.recovery then
                    for _, edit in pairs(state.edits) do
                        if api.nvim_buf_is_valid(edit) then
                            state.recovery:watch(edit)
                        end
                    end
                end
                kernel_changed(state)
                refresh(state)
            end
            api.nvim_set_current_buf(buf)
            if state.pending_preferences then
                restore_position(state, state.pending_preferences)
                state.pending_preferences = nil
            end
            return buf
        end
    end
    -- Validate rendering before replacing the current buffer.
    render.build(doc, {}, options)
    local buf = target or api.nvim_create_buf(true, false)
    local state = {
        buf = buf,
        doc = doc,
        states = {},
        spans = {},
        edits = {},
        queue = {},
        ready = false,
        output_views = {},
        inspectors = {},
        editor_cells = {},
        execution = setmetatable({}, { __mode = "k" }),
        generation = 0,
        history = cells.history(doc),
    }
    sessions[buf] = state
    state.recovery = recovery.attach(state, options)
    local preferences = state.recovery and state.recovery:preferences()
    restore_preferences(state, preferences)
    vim.bo[buf].buftype = target and "" or "acwrite"
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].swapfile = false
    vim.b[buf].notebook_view = buf
    images.prepare(buf, options)
    if not target then
        api.nvim_buf_set_name(buf, "notebook://" .. doc.path)
    end
    refresh(state)
    api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype = "notebook"
    vim.wo.wrap, vim.wo.linebreak, vim.wo.conceallevel = true, true, 2
    api.nvim_create_autocmd("BufWriteCmd", { buffer = buf, callback = guarded(M.save) })
    api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
        buffer = buf,
        once = true,
        callback = function()
            if state.recovery then
                state.recovery:close()
            end
            outline.clear(buf)
            sessions[buf] = nil
            status.stop(state)
            close_inspectors(state)
            kernel.stop(state.worker)
            kernel_changed(state)
        end,
    })
    api.nvim_create_autocmd({ "CursorMoved", "BufEnter", "WinEnter" }, {
        buffer = buf,
        callback = function()
            if api.nvim_get_current_buf() == buf then
                status.highlight(state, selected(state))
                if state.recovery then
                    state.recovery:view_changed()
                end
            end
        end,
    })
    api.nvim_create_autocmd("BufWinEnter", {
        buffer = buf,
        callback = function()
            if api.nvim_get_current_buf() == buf then
                outline.enter(state)
            end
        end,
    })
    api.nvim_create_autocmd({ "BufLeave", "BufWinLeave" }, {
        buffer = buf,
        callback = function(args)
            outline.capture(state)
            if state.recovery then
                state.recovery:view_changed()
            end
            if args.event == "BufWinLeave" then
                outline.detach_window(state, api.nvim_get_current_win())
            end
        end,
    })
    attach_keys(buf)
    status.highlight(state, selected(state))
    restore_position(state, preferences)
    if state.recovery then
        local available = vim.tbl_filter(function(record)
            return not record.live
        end, state.recovery:candidates())
        state.recovery_available = #available
        if #available == 1 and available[1].compatible and options.recovery_auto ~= false then
            local ok, err = pcall(apply_recovery, state, available[1])
            if ok then
                state.recovery_available = 0
            end
            if not ok then
                notify("Recovery draft left untouched: " .. tostring(err), vim.log.levels.WARN)
            end
        elseif #available > 0 then
            notify "Notebook recovery draft available; :NotebookRecover to review or restore"
        end
    end
    return buf
end

function M.reload(discard)
    local state = current()
    if not discard then
        edits_saved(state)
        assert(not state.doc.dirty, "Notebook has unsaved changes; save it or use :NotebookReload!")
    end
    return M.open(state.doc.path, state.buf, discard)
end

function M.setup(opts)
    options = vim.tbl_extend("force", options, opts or {})
    vim.treesitter.language.register("markdown", "notebook")
    local group = api.nvim_create_augroup("NotebookFiles", { clear = true })
    api.nvim_create_autocmd(
        { "BufEnter", "BufWinEnter", "WinEnter" },
        { group = group, callback = outline.guard_window }
    )
    if options.auto_open then
        api.nvim_create_autocmd("BufReadCmd", {
            group = group,
            pattern = "*.ipynb",
            callback = guarded(function(args)
                M.open(args.file, args.buf)
            end),
            desc = "Read Jupyter notebook directly without text conversion",
        })
    end
    local commands = {
        NotebookRun = M.run,
        NotebookKernelPick = M.pick_kernel,
        NotebookRecover = M.recover,
        NotebookRecoveryDiff = M.recovery_diff,
        NotebookRecoveryDiscard = M.recovery_discard,
        NotebookFoldSection = function()
            M.fold_section(true)
        end,
        NotebookUnfoldSection = function()
            M.fold_section(false)
        end,
        NotebookRunAll = M.run_all,
        NotebookRunAdvance = M.run_advance,
        NotebookActions = function()
            M.actions()
        end,
        NotebookApplyEdits = M.apply_edits,
        NotebookUndo = M.undo,
        NotebookRedo = M.redo,
        NotebookCellDelete = function()
            M.cell_action "delete"
        end,
        NotebookCellDuplicate = function()
            M.cell_action "duplicate"
        end,
        NotebookCellSplit = function()
            M.cell_action "split"
        end,
        NotebookCellMerge = function()
            M.cell_action "merge"
        end,
        NotebookEditCell = M.edit,
        NotebookSave = M.save,
        NotebookInterrupt = M.interrupt,
        NotebookRestart = M.restart,
        NotebookStop = M.stop,
        NotebookInfo = M.info,
        NotebookImage = M.image,
        NotebookOutputClear = M.clear_output,
        NotebookOutputExpand = function()
            M.expand_output(true)
        end,
        NotebookOutputLimit = function()
            M.expand_output(false)
        end,
    }
    for name, callback in pairs(commands) do
        api.nvim_create_user_command(name, guarded(callback), {})
    end
    api.nvim_create_user_command(
        "NotebookReload",
        guarded(function(args)
            M.reload(args.bang)
        end),
        { bang = true, desc = "Reload notebook; bang explicitly discards current drafts and changes" }
    )
    api.nvim_create_user_command(
        "NotebookOutline",
        guarded(function(args)
            M.outline(args.args ~= "" and args.args or nil)
        end),
        {
            nargs = "?",
            complete = function()
                return { "all", "headings", "errors", "running" }
            end,
        }
    )
    api.nvim_create_user_command(
        "NotebookRecoveryExport",
        guarded(function(args)
            M.recovery_export(args.fargs[1] or "")
        end),
        { nargs = "?", complete = "file" }
    )
    api.nvim_create_user_command(
        "NotebookCellAdd",
        guarded(function(args)
            assert(#args.fargs <= 2, "Usage: NotebookCellAdd [above|below] [code|markdown|raw]")
            local where = args.fargs[1] or "below"
            assert(where == "above" or where == "below", "Choose above or below")
            M.cell_action("add", { above = where == "above", kind = args.fargs[2] or "code" })
        end),
        {
            nargs = "*",
            complete = function()
                return { "above", "below" }
            end,
        }
    )
    api.nvim_create_user_command(
        "NotebookCellMove",
        guarded(function(args)
            assert(args.args == "up" or args.args == "down", "Choose up or down")
            M.cell_action("move", { direction = args.args == "up" and -1 or 1 })
        end),
        {
            nargs = 1,
            complete = function()
                return { "up", "down" }
            end,
        }
    )
    api.nvim_create_user_command(
        "NotebookCellType",
        guarded(function(args)
            if args.args == "" then
                M.actions "type"
            else
                M.cell_action("type", { kind = args.args })
            end
        end),
        {
            nargs = "?",
            complete = function()
                return { "code", "markdown", "raw" }
            end,
        }
    )
    api.nvim_create_user_command(
        "NotebookOutputToggle",
        guarded(function(args)
            M.toggle_output(args.bang)
        end),
        { bang = true, desc = "Toggle cell output; bang toggles all notebook outputs" }
    )
    api.nvim_create_user_command(
        "NotebookTable",
        guarded(function(args)
            local number = args.args ~= "" and tonumber(args.args) or nil
            assert(args.args == "" or number and number >= 1 and number % 1 == 0, "Provide a positive table number")
            M.table_view(number)
        end),
        { nargs = "?", desc = "Inspect a full saved table in a scrollable split" }
    )
    api.nvim_create_user_command(
        "NotebookOpen",
        guarded(function(args)
            local path = args.fargs[1] or api.nvim_buf_get_name(0)
            M.open(path)
        end),
        { nargs = "?", complete = "file", desc = "Open and render a Jupyter notebook" }
    )
    api.nvim_create_user_command(
        "NotebookKernel",
        guarded(function(args)
            M.start(args.args)
        end),
        { nargs = "?" }
    )
    api.nvim_create_user_command(
        "NotebookNext",
        guarded(function()
            M.jump(1)
        end),
        {}
    )
    api.nvim_create_user_command(
        "NotebookPrevious",
        guarded(function()
            M.jump(-1)
        end),
        {}
    )
    api.nvim_create_autocmd("VimLeavePre", {
        group = api.nvim_create_augroup("NotebookKernelCleanup", { clear = true }),
        callback = function()
            for _, state in pairs(sessions) do
                if state.recovery then
                    state.recovery:close()
                end
                status.stop(state)
            end
            kernel.stop_all()
        end,
    })
end

return M
