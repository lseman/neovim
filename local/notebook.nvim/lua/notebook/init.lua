-- Public notebook API: opening, saving, reloading, and setup.
local M = {}
M.variables = function()
    require("notebook.inspect").variables()
end
M.history = function()
    require("notebook.inspect").history()
end
local api = vim.api
local document = require "notebook.document"
local images = require "notebook.images"
local kernel = require "notebook.kernel"
local outline = require "notebook.outline"
local render = require "notebook.render"
local session = require "notebook.session"
local status = require "notebook.status"
local sessions = session.sessions
local options = session.options
local kernel_changed = session.kernel_changed
local notify = session.notify
local current = session.current
local selected = session.selected
local refresh = session.refresh
local close_inspectors = session.close_inspectors
local edits_saved = session.edits_saved
local guarded = session.guarded
-- Register commands on startup, load their implementations on first use.
local function export(module, names)
    for _, name in ipairs(names) do
        M[name] = function(...)
            return require(module)[name](...)
        end
    end
end

export("notebook.execution", {
    "run",
    "run_all",
    "run_above",
    "run_below",
    "run_advance",
    "start",
    "pick_kernel",
    "interrupt",
    "restart",
    "stop",
})
export("notebook.cell_editor", { "cell_action", "undo", "redo", "apply_edits", "actions", "edit", "edit_at" })
export("notebook.output_views", { "toggle_output", "expand_output", "clear_output", "table_view" })
export("notebook.navigation", { "jump", "outline", "fold_section" })
export("notebook.recovery_actions", { "recover", "recovery_diff", "recovery_export", "recovery_discard" })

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

function M.open(path, target, discard)
    local cells = require "notebook.cells"
    local editing = require "notebook.editing"
    local recovery = require "notebook.recovery"
    local attach_keys = require("notebook.keys").attach
    local restore = require "notebook.recovery_actions"
    local restore_preferences, restore_position = restore.restore_preferences, restore.restore_position
    local apply_recovery = restore.apply_recovery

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
                state.preparing = nil
                state.execution_history = nil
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
    for key, value in pairs(opts or {}) do
        options[key] = value
    end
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
    require("notebook.commands").register()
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
