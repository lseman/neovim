-- One discoverable menu, using the host's configured vim.ui.select picker.
local M = {}
function M.list(controller, state, index)
    local result = {}
    local cell = index and state.doc.data.cells[index]
    local dirty = false
    for _, buf in pairs(state.edits) do
        if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].modified then
            dirty = true
        end
    end
    local idle = not state.active and #state.queue == 0 and not dirty
    local function add(label, key, run, group)
        result[#result + 1] = { label = label, key = key, run = run, group = group }
    end
    if dirty then
        add("Apply cell edits", ":NotebookApplyEdits", controller.apply_edits)
    end
    if cell then
        add("Notebook outline", "Space mn", controller.outline)
    end
    local has_errors = false
    for _, candidate in ipairs(state.doc.data.cells) do
        for _, output in ipairs(candidate.outputs or {}) do
            has_errors = has_errors or output.output_type == "error"
        end
    end
    if has_errors then
        add("Jump to an error", ":NotebookOutline errors", function()
            controller.outline "errors"
        end)
    end
    if state.ready and not state.active and #state.queue == 0 and state.kernel_language == "python" then
        add("Inspect Python variables", ":NotebookVariables", controller.variables)
    end
    if state.execution_history and #state.execution_history > 0 then
        add("Execution history", ":NotebookHistory", controller.history)
    end
    if state.active then
        add("Jump to running cell", ":NotebookOutline running", function()
            controller.outline "running"
        end)
    end
    if cell then
        local row = state.spans[index].start
        if vim.api.nvim_get_current_buf() == state.buf then
            row = vim.api.nvim_win_get_cursor(0)[1] - 1
        elseif require("notebook.editing").cell(state, vim.api.nvim_get_current_buf()) then
            row = state.spans[index].source + vim.api.nvim_win_get_cursor(0)[1] - 1
        end
        if require("notebook.outline").section_at(state, row) then
            add("Fold current section", ":NotebookFoldSection", function()
                controller.fold_section(true)
            end)
            add("Unfold current section", ":NotebookUnfoldSection", function()
                controller.fold_section(false)
            end)
        end
    end
    if state.recovery and (state.recovery_available or 0) > 0 then
        add("Recover notebook draft", ":NotebookRecover", controller.recover)
    end
    if state.recovery_choice then
        add("Compare recovery draft", ":NotebookRecoveryDiff", controller.recovery_diff)
        add("Export recovery draft", ":NotebookRecoveryExport", controller.recovery_export)
        add("Discard selected recovery draft", ":NotebookRecoveryDiscard", controller.recovery_discard)
    end
    if cell then
        add("Edit cell", "Enter / Space ce", controller.edit)
    end
    if cell then
        add("Run and advance", "Shift+Enter", controller.run_advance)
    end
    if cell and cell.cell_type == "code" and not dirty then
        add("Run current cell", "F5", controller.run)
    end
    local above, below = false, false
    for i, candidate in ipairs(state.doc.data.cells) do
        if candidate.cell_type == "code" and require("notebook.document").text(candidate.source):match "%S" then
            if index and i < index then
                above = true
            else
                below = true
            end
            if above and below then
                break
            end
        end
    end
    if not dirty and cell and above then
        add("Run cells above", ":NotebookRunAbove", controller.run_above)
    end
    if not dirty and cell and below then
        add("Run from current cell", ":NotebookRunBelow", controller.run_below)
    end
    if not dirty and (above or below) then
        add("Run all cells", "F6", controller.run_all)
    end
    if idle then
        add("Insert code cell above", "Space mca", function()
            controller.cell_action("add", { above = true })
        end)
        add("Insert code cell below", "Space mcb", function()
            controller.cell_action "add"
        end)
        if cell then
            add("Duplicate cell", "Space mcD", function()
                controller.cell_action "duplicate"
            end)
            add("Delete cell", "Space mcd", function()
                controller.cell_action "delete"
            end)
            if index > 1 then
                add("Move cell up", "Space mck", function()
                    controller.cell_action("move", { direction = -1 })
                end)
            end
            if index < #state.doc.data.cells then
                add("Move cell down", "Space mcj", function()
                    controller.cell_action("move", { direction = 1 })
                end)
            end
            if require("notebook.editing").can_split(state, index) then
                add("Split cell at cursor", "Space mcs", function()
                    controller.cell_action "split"
                end)
            end
            local following = state.doc.data.cells[index + 1]
            if following and following.cell_type == cell.cell_type then
                add("Merge with next cell", "Space mcm", function()
                    controller.cell_action "merge"
                end)
            end
            for _, cell_type in ipairs({ "code", "markdown", "raw" }) do
                if cell.cell_type ~= cell_type then
                    add("Convert cell to " .. cell_type, "Space mct", function()
                        controller.cell_action("type", { kind = cell_type })
                    end, "type")
                end
            end
        end
        if #state.history.undo > 0 then
            add("Undo notebook edit", "Space mu", controller.undo)
        end
        if #state.history.redo > 0 then
            add("Redo notebook edit", "Space mU", controller.redo)
        end
    end
    if cell and cell.cell_type == "code" and #cell.outputs > 0 then
        add("Toggle cell output", "Space moo", controller.toggle_output)
        add("Toggle full cell output", "Space moe", controller.expand_output)
        if #require("notebook.tables").from_cell(cell) > 0 then
            add("Inspect a saved table", "Space mot", controller.table_view)
        end
        if idle then
            add("Clear cell output", "Space moc", controller.clear_output)
        end
    end
    if require("notebook.images").has(state.buf) then
        add("Inspect nearest image", "Space moi", controller.image)
    end
    if not state.active and #state.queue == 0 then
        add("Pick notebook kernel", "Space mkp", controller.pick_kernel)
    end
    if state.active then
        add("Interrupt execution", "Space mkx", controller.interrupt)
    end
    if state.worker and not state.worker.closed then
        add("Restart kernel", "Space mkr", controller.restart)
        add("Stop kernel", "Space mks", controller.stop)
    else
        add("Start kernel", "Space mki", controller.start)
    end
    if not dirty then
        add("Save notebook", ":NotebookSave", controller.save)
    end
    add("Notebook information", ":NotebookInfo", controller.info)
    return result
end
return M
