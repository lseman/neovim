-- Buffer-local mappings for notebook views, cell editors, and table inspectors.
local M = {}
local api = vim.api
local editing = require "notebook.editing"
local session = require "notebook.session"
local status = require "notebook.status"
local sessions = session.sessions
local notify = session.notify
local guarded = session.guarded

function M.attach(buf)
    -- Required here: the public module loads this one.
    local notebook = require "notebook"
    local function map(lhs, callback, desc)
        vim.keymap.set("n", lhs, guarded(callback), { buffer = buf, silent = true, desc = desc })
    end
    map("]c", function()
        notebook.jump(1)
    end, "Next notebook cell")
    map("[c", function()
        notebook.jump(-1)
    end, "Previous notebook cell")
    map("<leader>ce", notebook.edit, "Edit notebook cell")
    map("<leader>m?", notebook.actions, "Notebook actions")
    map("<leader>mn", notebook.outline, "Notebook outline")
    map("<leader>mu", notebook.undo, "Undo notebook edit")
    map("<leader>mU", notebook.redo, "Redo notebook edit")
    map("<leader>mca", function()
        notebook.cell_action("add", { above = true })
    end, "Insert notebook cell above")
    map("<leader>mcb", function()
        notebook.cell_action "add"
    end, "Insert notebook cell below")
    map("<leader>mcd", function()
        notebook.cell_action "delete"
    end, "Delete notebook cell")
    map("<leader>mcD", function()
        notebook.cell_action "duplicate"
    end, "Duplicate notebook cell")
    map("<leader>mck", function()
        notebook.cell_action("move", { direction = -1 })
    end, "Move notebook cell up")
    map("<leader>mcj", function()
        notebook.cell_action("move", { direction = 1 })
    end, "Move notebook cell down")
    map("<leader>mcs", function()
        notebook.cell_action "split"
    end, "Split notebook cell at cursor")
    map("<leader>mcm", function()
        notebook.cell_action "merge"
    end, "Merge with next notebook cell")
    map("<leader>mct", function()
        notebook.actions "type"
    end, "Change notebook cell type")
    map("<S-CR>", notebook.run_advance, "Run notebook cell and advance")
    if buf == vim.b[buf].notebook_view then
        map("<CR>", notebook.edit, "Edit notebook cell")
        map("u", notebook.undo, "Undo notebook edit")
        map("<C-r>", notebook.redo, "Redo notebook edit")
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
                local ok, err = pcall(notebook.run_advance)
                if not ok then
                    notify(err, vim.log.levels.ERROR)
                end
            end)
        end, { buffer = buf, silent = true, desc = "Apply cell, run and advance" })
    end
    map("<leader>mr", notebook.run, "Run current notebook cell")
    map("<leader>ma", notebook.run_all, "Run all notebook cells")
    map("<leader>mkp", notebook.pick_kernel, "Pick notebook kernel")
    map("<leader>mki", notebook.start, "Start notebook kernel")
    map("<leader>mkx", notebook.interrupt, "Interrupt notebook kernel")
    map("<leader>mkr", notebook.restart, "Restart notebook kernel")
    map("<leader>mks", notebook.stop, "Stop notebook kernel")
    map("<leader>moi", notebook.image, "Show notebook image")
    map("<leader>moo", notebook.toggle_output, "Toggle notebook cell output")
    map("<leader>moe", notebook.expand_output, "Toggle full notebook cell output")
    map("<leader>mot", notebook.table_view, "Inspect notebook table")
    map("<leader>moc", notebook.clear_output, "Clear notebook cell output")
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
    map("<F5>", notebook.run, "Run current cell (F5)")
    map("<F6>", notebook.run_all, "Run all cells (F6)")
    map("<F7>", function()
        notebook.jump(1)
    end, "Next cell (F7)")
    map("<F8>", function()
        notebook.jump(-1)
    end, "Previous cell (F8)")
end

return M
