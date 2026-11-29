local M = {}
local watches = {}

-- Molten has no execution-finished event. Track its running-cell extmarks,
-- tolerating short gaps between queued cells and cleaning up with the buffer.
local function watch(bufnr, handle)
    local ns = vim.api.nvim_get_namespaces()["molten-extmarks"]
    if not ns then
        handle:finish()
        return
    end
    if watches[bufnr] then
        watches[bufnr]()
    end
    local timer = vim.uv.new_timer()
    local deleted, closed
    local function finish()
        if closed then
            return
        end
        closed = true
        watches[bufnr] = nil
        timer:stop()
        timer:close()
        if deleted then
            pcall(vim.api.nvim_del_autocmd, deleted)
        end
        handle:finish()
    end
    watches[bufnr] = finish
    deleted = vim.api.nvim_create_autocmd("BufWipeout", { buffer = bufnr, once = true, callback = finish })
    local started = vim.uv.now()
    local seen_running, quiet_since
    timer:start(
        200,
        200,
        vim.schedule_wrap(function()
            if closed then
                return
            end
            if not vim.api.nvim_buf_is_loaded(bufnr) then
                finish()
                return
            end
            local marks = vim.api.nvim_buf_get_extmarks(bufnr, ns, 0, -1, { details = true })
            local running = false
            for _, mark in ipairs(marks) do
                local details = mark[4]
                local segments = vim.deepcopy(details.virt_text or {})
                for _, line in ipairs(details.virt_lines or {}) do
                    vim.list_extend(segments, line)
                end
                for _, segment in ipairs(segments) do
                    if segment[1]:find("Running", 1, true) then
                        running = true
                        break
                    end
                end
                if running then
                    break
                end
            end
            if running then
                seen_running, quiet_since = true, nil
            else
                quiet_since = quiet_since or vim.uv.now()
            end
            local elapsed = vim.uv.now() - started
            if
                (quiet_since and vim.uv.now() - quiet_since > (seen_running and 500 or 1000))
                or elapsed > 10 * 60 * 1000
            then
                finish()
            end
        end)
    )
end

function M.run(title, message, run)
    local ok, progress = pcall(require, "fidget.progress")
    local handle = ok and progress.handle.create({ title = title, message = message, lsp_client = { name = "molten" } })
    local bufnr = vim.api.nvim_get_current_buf()
    local success, err = pcall(run)
    if not success then
        if handle then
            handle:finish()
        end
        vim.notify(tostring(err), vim.log.levels.ERROR)
        return
    end
    if handle then
        watch(bufnr, handle)
    end
end

return M
