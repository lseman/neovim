-- Read-only comparison stays separate from the editable notebook and its execution commands.
local M = {}
local api = vim.api
function M.open(state, record)
    local recovered = state.recovery:materialize(record)
    local current = vim.deepcopy(state.doc.data)
    local doc = { data = current }
    for index, buf in pairs(state.edits) do
        if api.nvim_buf_is_valid(buf) and vim.bo[buf].modified then
            require("notebook.document").set_source(
                doc,
                index,
                table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
            )
        end
    end
    local render = require "notebook.render"
    local left = render.build(
        { path = state.doc.path, data = current },
        {},
        { math = false, max_output_lines = math.huge }
    )
    local right = render.build(
        { path = state.doc.path, data = recovered },
        {},
        { math = false, max_output_lines = math.huge }
    )
    vim.cmd.tabnew()
    local tab = api.nvim_get_current_tabpage()
    local placeholder = api.nvim_get_current_buf()
    local buffers = {}
    local function make(lines, label)
        local buf = api.nvim_create_buf(false, true)
        buffers[#buffers + 1] = buf
        state.inspectors[buf] = true
        vim.b[buf].notebook_recovery_owner = state.buf
        vim.bo[buf].bufhidden = "wipe"
        vim.bo[buf].swapfile = false
        api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        vim.bo[buf].filetype = "text"
        vim.bo[buf].modifiable, vim.bo[buf].readonly = false, true
        api.nvim_win_set_buf(0, buf)
        vim.wo.winbar = label .. " · q close"
        vim.wo.wrap = false
        vim.cmd.diffthis()
        api.nvim_create_autocmd("BufWipeout", {
            buffer = buf,
            once = true,
            callback = function()
                state.inspectors[buf] = nil
            end,
        })
        vim.keymap.set("n", "q", function()
            if api.nvim_tabpage_is_valid(tab) and #api.nvim_tabpage_list_wins(tab) == 2 then
                local own = true
                for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
                    own = own and vim.tbl_contains(buffers, api.nvim_win_get_buf(win))
                end
                if own then
                    vim.cmd.tabclose()
                    return
                end
            end
            for _, candidate in ipairs(buffers) do
                if api.nvim_buf_is_valid(candidate) then
                    api.nvim_buf_delete(candidate, { force = true })
                end
            end
        end, { buffer = buf, desc = "Close notebook recovery comparison", silent = true })
        return buf
    end
    make(left, "Current notebook")
    api.nvim_buf_delete(placeholder, { force = true })
    vim.cmd.vsplit()
    make(right, "Recovery draft · :NotebookRecoveryExport to save separately")
    return buffers
end
return M
