local M = {}
local kernel = require "notebook.kernel"
local sequence = 0

function M.request(state, op, code, cursor, callback)
    if
        not state
        or not state.ready
        or state.active
        or #state.queue > 0
        or not state.worker
        or state.worker.closed
        or state.intelligence
    then
        callback(nil)
        return
    end
    sequence = sequence + 1
    local request = { id = tostring(sequence), worker = state.worker }
    state.intelligence = request
    request.finish = function(content)
        if state.intelligence ~= request then
            return
        end
        state.intelligence = nil
        if state.worker ~= request.worker or request.worker.closed or not state.ready or state.active then
            content = nil
        end
        if not request.cancelled then
            callback(content)
        end
    end
    vim.defer_fn(function()
        request.finish(nil)
    end, op == "variables" and 2200 or 250)
    if not pcall(kernel.send, request.worker, { op = op, id = request.id, code = code, cursor = cursor }) then
        request.finish(nil)
    end
    return function()
        request.cancelled = true
    end
end

function M.receive(state, event)
    local request = state.intelligence
    if request and request.id == event.id then
        request.finish(event.content)
    end
end

return M
