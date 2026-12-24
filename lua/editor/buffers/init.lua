-- One content-based resource policy, including converted notebook buffers.
local M = { large_file_bytes = 1024 * 1024, treesitter_bytes = 200 * 1024, max_lines = 20000, max_average_line = 1000 }
local api = vim.api
local states, pending = {}, {}

local function release_window(state, win, buf, keep)
    local method = state.windows[win]
    if
        method
        and api.nvim_win_is_valid(win)
        and api.nvim_win_get_buf(win) == buf
        and vim.wo[win].foldmethod == "manual"
    then
        vim.wo[win].foldmethod = method
    end
    if not keep then
        state.windows[win] = nil
    end
end

function M.inspect(buf, limit)
    buf = buf and buf ~= 0 and buf or api.nvim_get_current_buf()
    local result =
        { buffer = buf, bytes = 0, lines = 0, average_line = 0, reasons = {}, restricted = false, treesitter = false }
    if not api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" then
        return result
    end
    result.lines = api.nvim_buf_line_count(buf)
    result.bytes = math.max(0, api.nvim_buf_get_offset(buf, result.lines))
    result.average_line = math.max(0, (result.bytes - result.lines) / math.max(result.lines, 1))
    if result.bytes >= (limit or M.large_file_bytes) then
        result.reasons[#result.reasons + 1] = "content size"
    end
    if result.lines > M.max_lines then
        result.reasons[#result.reasons + 1] = "line count"
    end
    if result.average_line > M.max_average_line then
        result.reasons[#result.reasons + 1] = "average line length"
    end
    -- Retain legacy explicit flags for callers that have not enabled policy management.
    if not states[buf] and vim.b[buf].large_file then
        result.reasons[#result.reasons + 1] = "explicit large-file flag"
    end
    result.restricted = #result.reasons > 0
    result.treesitter = not result.restricted and result.bytes < M.treesitter_bytes
    return result
end

function M.is_large(buf, limit)
    return M.inspect(buf, limit).restricted
end

function M.refresh(buf)
    buf = buf and buf ~= 0 and buf or api.nvim_get_current_buf()
    if not api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" then
        return
    end
    local previous = states[buf]
    local state = previous or { windows = {} }
    -- The policy owns this compatibility flag after its first inspection.
    states[buf] = state
    local decision = M.inspect(buf)
    vim.b[buf].large_file = decision.restricted or nil
    if decision.restricted then
        if state.undo == nil then
            state.undo = vim.bo[buf].undofile
        end
        if state.swap == nil then
            state.swap = vim.bo[buf].swapfile
        end
        vim.bo[buf].swapfile = false
        vim.bo[buf].undofile = false
        for _, win in ipairs(vim.fn.win_findbuf(buf)) do
            if not state.windows[win] then
                local method = vim.wo[win].foldmethod
                -- A split can inherit the policy's manual setting from its source window.
                if method == "manual" then
                    for other, saved in pairs(state.windows) do
                        if api.nvim_win_is_valid(other) and api.nvim_win_get_buf(other) == buf then
                            method = saved
                            break
                        end
                    end
                end
                state.windows[win] = method
            end
            vim.wo[win].foldmethod = "manual"
        end
    else
        if state.undo ~= nil and not vim.bo[buf].undofile then
            vim.bo[buf].undofile = state.undo
        end
        if state.swap ~= nil and not vim.bo[buf].swapfile then
            vim.bo[buf].swapfile = state.swap
        end
        state.swap = nil
        state.undo = nil
        for win in pairs(state.windows) do
            if not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) == buf then
                release_window(state, win, buf)
            end
        end
    end
    if not decision.treesitter then
        if not state.stopped then
            state.highlight = vim.b[buf].ts_highlight
        end
        state.stopped = true
        if vim.bo[buf].indentexpr:find("treesitter", 1, true) then
            state.indent = state.indent or vim.bo[buf].indentexpr
            vim.bo[buf].indentexpr = ""
        end
        vim.treesitter.stop(buf)
    elseif state.stopped then
        if state.indent and vim.bo[buf].indentexpr == "" then
            vim.bo[buf].indentexpr = state.indent
        end
        if state.highlight ~= false and package.loaded["nvim-treesitter"] then
            local ok = pcall(vim.treesitter.start, buf)
            if ok and vim.bo[buf].indentexpr == "" then
                vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
            end
        end
        state.stopped, state.indent = nil, nil
    end
    local changed = not state.decision
        or state.decision.restricted ~= decision.restricted
        or state.decision.treesitter ~= decision.treesitter
    state.decision = decision
    if changed then
        api.nvim_exec_autocmds(
            "User",
            { pattern = "BufferPolicyChanged", data = { buf = buf, restricted = decision.restricted } }
        )
    end
    return decision
end

function M.info()
    local result = M.inspect()
    vim.notify(
        string.format(
            "Content: %d bytes, %d lines, %.0f average columns\nResource guards: %s\nTree-sitter: %s",
            result.bytes,
            result.lines,
            result.average_line,
            result.restricted and table.concat(result.reasons, ", ") or "none",
            result.treesitter and "allowed" or "disabled by content limits"
        ),
        vim.log.levels.INFO,
        { title = "Buffer policy" }
    )
    return result
end

function M.has_modified()
    for _, buf in ipairs(api.nvim_list_bufs()) do
        if api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" and vim.bo[buf].modified then
            return true
        end
    end
    return false
end

function M.setup()
    local group = api.nvim_create_augroup("BufferResourcePolicy", { clear = true })
    api.nvim_create_autocmd({ "BufReadPost", "FileType", "BufWinEnter", "BufWritePost" }, {
        group = group,
        callback = function(args)
            M.refresh(args.buf)
        end,
    })
    api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
        group = group,
        callback = function(args)
            local buf = args.buf
            if pending[buf] then
                return
            end
            pending[buf] = true
            vim.defer_fn(function()
                if pending[buf] then
                    pending[buf] = nil
                    M.refresh(buf)
                end
            end, 200)
        end,
    })
    api.nvim_create_autocmd("BufWinLeave", {
        group = group,
        callback = function(args)
            local state = states[args.buf]
            if state then
                release_window(state, api.nvim_get_current_win(), args.buf, true)
            end
        end,
    })
    api.nvim_create_autocmd("WinClosed", {
        group = group,
        callback = function(args)
            for _, state in pairs(states) do
                state.windows[tonumber(args.match)] = nil
            end
        end,
    })
    api.nvim_create_autocmd("BufWipeout", {
        group = group,
        callback = function(args)
            local state = states[args.buf]
            if state then
                for win in pairs(state.windows) do
                    release_window(state, win, args.buf)
                end
            end
            states[args.buf], pending[args.buf] = nil, nil
        end,
    })
    api.nvim_create_user_command("BufferInfo", M.info, { desc = "Explain content limits and resource guards" })
    for _, buf in ipairs(api.nvim_list_bufs()) do
        M.refresh(buf)
    end
end

return M
