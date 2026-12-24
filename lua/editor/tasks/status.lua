local M = {}
local ticker

function M.refresh(tasks)
    for _, task in pairs(tasks) do
        local seconds = math.floor((vim.uv.hrtime() - task.started) / 1e9)
        local elapsed = seconds < 60 and (seconds .. "s")
            or string.format("%dm%02ds", math.floor(seconds / 60), seconds % 60)
        task.status = "▶ " .. task.label .. " · " .. elapsed
    end
    if not next(tasks) and ticker then
        ticker:stop()
        ticker:close()
        ticker = nil
    end
    vim.api.nvim_exec_autocmds("User", { pattern = "ProjectTaskChanged", modeline = false })
end

function M.start(tasks)
    if not ticker then
        ticker = assert(vim.uv.new_timer())
        ticker:start(
            1000,
            1000,
            vim.schedule_wrap(function()
                M.refresh(tasks)
            end)
        )
        ticker:unref()
    end
    M.refresh(tasks)
end

return M
