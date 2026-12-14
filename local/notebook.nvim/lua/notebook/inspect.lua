local M = {}
local session = require "notebook.session"

function M.variables()
    local state = session.current()
    if not state.ready or state.kernel_language ~= "python" then
        return session.notify "Run a Python cell first"
    end
    local origin = vim.api.nvim_get_current_buf()
    require("notebook.intelligence").request(state, "variables", "", 0, function(items)
        if session.sessions[state.buf] ~= state or vim.api.nvim_get_current_buf() ~= origin then
            return
        end
        if not vim.islist(items) then
            return session.notify "Variables unavailable. Retry when the Python kernel is idle."
        end
        if #items == 0 then
            return session.notify "No public Python variables"
        end
        table.sort(items, function(a, b)
            return a.name < b.name
        end)
        vim.ui.select(items, {
            prompt = "Python variables · select to copy name",
            format_item = function(item)
                local columns = #item.columns > 0 and (" · " .. table.concat(item.columns, ", ")) or ""
                return ("%s  %s  %s%s"):format(item.name, item.kind, item.detail, columns):gsub("%c", " ")
            end,
        }, function(item)
            if item then
                vim.fn.setreg('"', item.name)
            end
        end)
    end)
end

function M.history()
    local state = session.current()
    if not state.execution_history or #state.execution_history == 0 then
        return session.notify "No completed executions in this notebook"
    end
    vim.ui.select(vim.list_slice(state.execution_history), {
        prompt = "Execution history · select to jump",
        format_item = function(item)
            return ("Cell %d · %s · %.2fs · %s"):format(item.index, item.outcome, item.elapsed, item.preview)
        end,
    }, function(item)
        if not item or session.sessions[state.buf] ~= state then
            return
        end
        local index = item.ref[1] and require("notebook.cells").index(state.doc, item.ref[1])
        if not index then
            return session.notify "This cell is no longer in the notebook"
        end
        session.focus(state, index)
    end)
end

return M
