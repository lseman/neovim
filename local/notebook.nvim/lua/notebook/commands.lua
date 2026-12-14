-- User commands over the public notebook functions.
local M = {}
local api = vim.api
local session = require "notebook.session"
local guarded = session.guarded

function M.register()
    local notebook = require "notebook"
    local commands = {
        NotebookRun = notebook.run,
        NotebookKernelPick = notebook.pick_kernel,
        NotebookRecover = notebook.recover,
        NotebookRecoveryDiff = notebook.recovery_diff,
        NotebookRecoveryDiscard = notebook.recovery_discard,
        NotebookFoldSection = function()
            notebook.fold_section(true)
        end,
        NotebookUnfoldSection = function()
            notebook.fold_section(false)
        end,
        NotebookRunAll = notebook.run_all,
        NotebookRunAbove = notebook.run_above,
        NotebookRunBelow = notebook.run_below,
        NotebookRunAdvance = notebook.run_advance,
        NotebookActions = function()
            notebook.actions()
        end,
        NotebookApplyEdits = notebook.apply_edits,
        NotebookUndo = notebook.undo,
        NotebookRedo = notebook.redo,
        NotebookCellDelete = function()
            notebook.cell_action "delete"
        end,
        NotebookCellDuplicate = function()
            notebook.cell_action "duplicate"
        end,
        NotebookCellSplit = function()
            notebook.cell_action "split"
        end,
        NotebookCellMerge = function()
            notebook.cell_action "merge"
        end,
        NotebookEditCell = notebook.edit,
        NotebookSave = notebook.save,
        NotebookInterrupt = notebook.interrupt,
        NotebookRestart = notebook.restart,
        NotebookStop = notebook.stop,
        NotebookInfo = notebook.info,
        NotebookVariables = notebook.variables,
        NotebookHistory = notebook.history,
        NotebookImage = notebook.image,
        NotebookOutputClear = notebook.clear_output,
        NotebookOutputExpand = function()
            notebook.expand_output(true)
        end,
        NotebookOutputLimit = function()
            notebook.expand_output(false)
        end,
    }
    for name, callback in pairs(commands) do
        api.nvim_create_user_command(name, guarded(callback), {})
    end
    api.nvim_create_user_command(
        "NotebookReload",
        guarded(function(args)
            notebook.reload(args.bang)
        end),
        { bang = true, desc = "Reload notebook; bang explicitly discards current drafts and changes" }
    )
    api.nvim_create_user_command(
        "NotebookOutline",
        guarded(function(args)
            notebook.outline(args.args ~= "" and args.args or nil)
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
            notebook.recovery_export(args.fargs[1] or "")
        end),
        { nargs = "?", complete = "file" }
    )
    api.nvim_create_user_command(
        "NotebookCellAdd",
        guarded(function(args)
            assert(#args.fargs <= 2, "Usage: NotebookCellAdd [above|below] [code|markdown|raw]")
            local where = args.fargs[1] or "below"
            assert(where == "above" or where == "below", "Choose above or below")
            notebook.cell_action("add", { above = where == "above", kind = args.fargs[2] or "code" })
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
            notebook.cell_action("move", { direction = args.args == "up" and -1 or 1 })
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
                notebook.actions "type"
            else
                notebook.cell_action("type", { kind = args.args })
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
            notebook.toggle_output(args.bang)
        end),
        { bang = true, desc = "Toggle cell output; bang toggles all notebook outputs" }
    )
    api.nvim_create_user_command(
        "NotebookTable",
        guarded(function(args)
            local number = args.args ~= "" and tonumber(args.args) or nil
            assert(args.args == "" or number and number >= 1 and number % 1 == 0, "Provide a positive table number")
            notebook.table_view(number)
        end),
        { nargs = "?", desc = "Inspect a full saved table in a scrollable split" }
    )
    api.nvim_create_user_command(
        "NotebookOpen",
        guarded(function(args)
            local path = args.fargs[1] or api.nvim_buf_get_name(0)
            notebook.open(path)
        end),
        { nargs = "?", complete = "file", desc = "Open and render a Jupyter notebook" }
    )
    api.nvim_create_user_command(
        "NotebookKernel",
        guarded(function(args)
            notebook.start(args.args)
        end),
        { nargs = "?" }
    )
    api.nvim_create_user_command(
        "NotebookNext",
        guarded(function()
            notebook.jump(1)
        end),
        {}
    )
    api.nvim_create_user_command(
        "NotebookPrevious",
        guarded(function()
            notebook.jump(-1)
        end),
        {}
    )
end

return M
