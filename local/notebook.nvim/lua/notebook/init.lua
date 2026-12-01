local M = {}
local api = vim.api
local document = require "notebook.document"
local images = require "notebook.images"
local kernel = require "notebook.kernel"
local output = require "notebook.output"
local render = require "notebook.render"
local sessions = {}
local options = {}
local sequence = 0
local attach_keys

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
    local positions = {}
    for _, win in ipairs(vim.fn.win_findbuf(state.buf)) do
        local cursor = api.nvim_win_get_cursor(win)
        local index = render.cell_at(state.spans or {}, cursor[1] - 1)
        positions[win] =
            { index = index, offset = index and cursor[1] - 1 - state.spans[index].start or 0, col = cursor[2] }
    end
    local lines, spans, placements = render.build(state.doc, state.states, options)
    vim.bo[state.buf].modifiable = true
    render.apply(state.buf, lines)
    vim.bo[state.buf].modifiable = false
    vim.bo[state.buf].modified = state.doc.dirty
    state.spans = spans
    images.update(state.buf, placements)
    for win, position in pairs(positions) do
        if api.nvim_win_is_valid(win) and position.index and spans[position.index] then
            local span = spans[position.index]
            local row = math.min(span.finish, span.start + position.offset)
            api.nvim_win_set_cursor(win, { row + 1, math.min(position.col, #lines[row + 1]) })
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
        state.states[item.cell] = nil
    end
    state.queue = {}
end

local function fail(state, message)
    if state.failed then
        return
    end
    state.failed = true
    cancel_queue(state)
    if state.active then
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
    state.ready, state.failed = false, false
    if name then
        state.explicit_kernel = true
    end
    state.kernel_name = name or state.kernel_name or document.kernel(state.doc)
    local interpreter
    if not state.explicit_kernel and options.kernel_python ~= false then
        if type(options.kernel_python) == "function" then
            interpreter = options.kernel_python(state.doc.path)
        else
            interpreter = options.kernel_python or kernel.project_python(state.doc.path)
        end
    end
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
        if event.event == "ready" then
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
        elseif state.active and event.id == state.active.id then
            local item = state.active
            local unchanged = document.text(state.doc.data.cells[item.cell].source) == item.code
            if event.event == "message" and unchanged then
                if event.type == "error" then
                    item.error = true
                end
                output.apply(state.doc, item.cell, event.type, event.content)
            elseif event.event == "done" or event.event == "cancelled" then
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
    output.clear(state.doc, item.cell)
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
    local added = false
    for _, index in ipairs(indexes) do
        local cell = state.doc.data.cells[index]
        if cell and cell.cell_type == "code" and document.text(cell.source):match "%S" then
            sequence = sequence + 1
            state.queue[#state.queue + 1] = { id = tostring(sequence), cell = index, code = document.text(cell.source) }
            state.states[index] = "queued"
            added = true
        end
    end
    if not added then
        return notify "Select a nonempty code cell to execute"
    end
    local ok, err = pcall(start, state)
    if not ok then
        cancel_queue(state)
        error(err)
    end
    dispatch(state)
    refresh(state)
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
    start(state, name ~= "" and name or nil)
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
    cancel_queue(state)
    if not state.worker or state.worker.closed then
        return start(state)
    end
    if state.active then
        state.states[state.active.cell] = "cancelled"
    end
    state.active, state.ready = nil, false
    kernel.send(state.worker, { op = "restart" })
    redraw(state)
end

function M.stop()
    local state = current()
    cancel_queue(state)
    if state.active then
        state.states[state.active.cell] = "cancelled"
    end
    state.active, state.ready = nil, false
    kernel.stop(state.worker)
    kernel_changed(state)
    redraw(state)
end

function M.save()
    local state = current()
    edits_saved(state)
    document.save(state.doc)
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

function M.edit()
    local state = current()
    local index = assert(selected(state), "Notebook has no cells")
    local cell = state.doc.data.cells[index]
    local existing = state.edits[index]
    if existing and api.nvim_buf_is_valid(existing) then
        vim.cmd.sbuffer(existing)
        return existing
    end
    local buf = api.nvim_create_buf(true, false)
    state.edits[index] = buf
    vim.bo[buf].buftype = "acwrite"
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].swapfile = false
    vim.b[buf].notebook_view, vim.b[buf].notebook_cell = state.buf, index
    api.nvim_buf_set_name(buf, "notebook-cell://" .. state.buf .. "/" .. index)
    api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(document.text(cell.source), "\n", { plain = true }))
    vim.bo[buf].modified = false
    api.nvim_create_autocmd("BufWriteCmd", {
        buffer = buf,
        callback = function()
            local ok, err = pcall(function()
                assert(sessions[state.buf] == state, "Notebook view was closed; reopen it before saving this cell")
                local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
                document.set_source(state.doc, index, text)
                vim.bo[buf].modified = false
                refresh(state)
                notify "Cell updated; :NotebookSave writes the notebook file"
            end)
            if not ok then
                notify(err, vim.log.levels.ERROR)
            end
        end,
    })
    vim.cmd "belowright split"
    api.nvim_win_set_buf(0, buf)
    vim.bo[buf].filetype = cell.cell_type == "markdown" and "notebook"
        or cell.cell_type == "code" and document.language(state.doc)
        or "text"
    attach_keys(buf)
    return buf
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
        "State: " .. (state.active and "running" or state.ready and "ready" or "stopped/starting"),
        "Images: " .. images.info(state.buf),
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
    map("<leader>mr", M.run, "Run current notebook cell")
    map("<leader>ma", M.run_all, "Run all notebook cells")
    map("<leader>mki", M.start, "Start notebook kernel")
    map("<leader>mkx", M.interrupt, "Interrupt notebook kernel")
    map("<leader>mkr", M.restart, "Restart notebook kernel")
    map("<leader>mks", M.stop, "Stop notebook kernel")
    map("<leader>moi", M.image, "Show notebook image")
    map("<F5>", M.run, "Run current cell (F5)")
    map("<F6>", M.run_all, "Run all cells (F6)")
    map("<F7>", function()
        M.jump(1)
    end, "Next cell (F7)")
    map("<F8>", function()
        M.jump(-1)
    end, "Previous cell (F8)")
end

function M.open(path, target)
    assert(type(path) == "string" and path ~= "", "Provide a notebook path")
    local doc = document.load(path, options.max_file_bytes)
    for buf, state in pairs(sessions) do
        if state.doc.path == doc.path and api.nvim_buf_is_valid(buf) then
            if target == buf then
                -- A native :edit/:edit! read reloads the model as well as the view.
                edits_saved(state)
                kernel.stop(state.worker)
                state.worker, state.active, state.ready = nil, nil, false
                state.doc, state.states, state.queue = doc, {}, {}
                for index, edit in pairs(state.edits) do
                    if api.nvim_buf_is_valid(edit) and doc.data.cells[index] then
                        api.nvim_buf_set_lines(
                            edit,
                            0,
                            -1,
                            false,
                            vim.split(document.text(doc.data.cells[index].source), "\n", { plain = true })
                        )
                        vim.bo[edit].modified = false
                    end
                end
                refresh(state)
            end
            api.nvim_set_current_buf(buf)
            return buf
        end
    end
    -- Validate rendering before replacing the current buffer.
    render.build(doc, {}, options)
    local buf = target or api.nvim_create_buf(true, false)
    local state = { buf = buf, doc = doc, states = {}, spans = {}, edits = {}, queue = {}, ready = false }
    sessions[buf] = state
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
            sessions[buf] = nil
            kernel.stop(state.worker)
            kernel_changed(state)
        end,
    })
    attach_keys(buf)
    return buf
end

function M.setup(opts)
    options = vim.tbl_extend("force", options, opts or {})
    vim.treesitter.language.register("markdown", "notebook")
    local group = api.nvim_create_augroup("NotebookFiles", { clear = true })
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
        NotebookRunAll = M.run_all,
        NotebookEditCell = M.edit,
        NotebookSave = M.save,
        NotebookInterrupt = M.interrupt,
        NotebookRestart = M.restart,
        NotebookStop = M.stop,
        NotebookInfo = M.info,
        NotebookImage = M.image,
    }
    for name, callback in pairs(commands) do
        api.nvim_create_user_command(name, guarded(callback), {})
    end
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
        callback = kernel.stop_all,
    })
end

return M
