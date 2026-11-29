-- Tab membership is independent of Neovim's global buffer lifetime.
local M = {}
local api = vim.api
local tabs, closing, initializing = {}, {}, {}

local function eligible(buf)
    return api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted and vim.bo[buf].buftype == ""
end

local function add(tab, buf)
    if not eligible(buf) or (closing[tab] and closing[tab][buf]) then
        return
    end
    tabs[tab] = tabs[tab] or {}
    if not vim.tbl_contains(tabs[tab], buf) then
        tabs[tab][#tabs[tab] + 1] = buf
    end
end

local function visible(tab)
    if initializing[tab] then
        return
    end
    for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
        if api.nvim_win_get_config(win).relative == "" then
            add(tab, api.nvim_win_get_buf(win))
        end
    end
end

function M.list(tab)
    tab = tab or api.nvim_get_current_tabpage()
    if not api.nvim_tabpage_is_valid(tab) then
        return {}
    end
    visible(tab)
    local current = api.nvim_win_get_buf(api.nvim_tabpage_get_win(tab))
    tabs[tab] = vim.tbl_filter(function(buf)
        if not eligible(buf) or (closing[tab] and closing[tab][buf]) then
            return false
        end
        -- Drop unused startup placeholders once the tab contains real work.
        return buf == current
            or vim.bo[buf].modified
            or api.nvim_buf_get_name(buf) ~= ""
            or #api.nvim_tabpage_list_wins(tab) > 1
    end, tabs[tab] or {})
    return vim.deepcopy(tabs[tab])
end

function M.go(index)
    local buf = M.list()[index]
    if buf then
        api.nvim_set_current_buf(buf)
    else
        vim.notify("No buffer #" .. index .. " in this tab", vim.log.levels.WARN)
    end
end

function M.cycle(direction)
    local buffers = M.list()
    if #buffers == 0 then
        return
    end
    local index = vim.fn.index(buffers, api.nvim_get_current_buf())
    if index < 0 then
        index = direction > 0 and -1 or 0
    end
    api.nvim_set_current_buf(buffers[(index + direction) % #buffers + 1])
end

local function shared(buf, tab)
    for _, other in ipairs(api.nvim_list_tabpages()) do
        if other ~= tab and vim.tbl_contains(M.list(other), buf) then
            return true
        end
    end
    return false
end

function M.close(buf, tab)
    tab = tab or api.nvim_get_current_tabpage()
    buf = buf or api.nvim_get_current_buf()
    if not vim.tbl_contains(M.list(tab), buf) then
        return false
    end
    local keep = shared(buf, tab)
    if not keep and vim.bo[buf].modified then
        vim.notify("Buffer has unsaved changes; save it before closing.", vim.log.levels.WARN)
        return false
    end
    closing[tab] = closing[tab] or {}
    closing[tab][buf] = true
    local ok, err = pcall(function()
        local remaining = M.list(tab)
        local replacement = remaining[1]
        for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
            if api.nvim_win_get_buf(win) == buf then
                replacement = replacement or api.nvim_create_buf(true, false)
                api.nvim_win_set_buf(win, replacement)
            end
        end
        if not keep then
            api.nvim_buf_delete(buf, {})
        end
    end)
    closing[tab][buf] = nil
    if not ok then
        vim.notify(tostring(err), vim.log.levels.ERROR)
    end
    return ok
end

function M.close_others()
    local current = api.nvim_get_current_buf()
    if not eligible(current) then
        return
    end
    for _, buf in ipairs(M.list()) do
        if buf ~= current then
            M.close(buf)
        end
    end
end

local function picker_tab(filter)
    if filter and filter.current_win and api.nvim_win_is_valid(filter.current_win) then
        return api.nvim_win_get_tabpage(filter.current_win)
    end
    return api.nvim_get_current_tabpage()
end

function M.picker_options()
    return {
        title = "Buffers in this tab",
        filter = {
            filter = function(item, filter)
                return vim.tbl_contains(M.list(picker_tab(filter)), item.buf)
            end,
        },
        actions = {
            bufdelete = function(picker)
                local tab = picker_tab(picker:filter())
                picker.preview:reset()
                for _, item in ipairs(picker:selected({ fallback = true })) do
                    if item.buf then
                        M.close(item.buf, tab)
                    end
                end
                picker:refresh()
            end,
        },
    }
end

function M.snapshot()
    local result = {}
    for _, tab in ipairs(api.nvim_list_tabpages()) do
        local item = { buffers = {}, buffer_roots = {}, project_root = vim.t[tab].project_root }
        for _, buf in ipairs(M.list(tab)) do
            local name = api.nvim_buf_get_name(buf)
            if name ~= "" and not name:match "^%w[%w+.-]*://" then
                item.buffers[#item.buffers + 1] = name
                if type(vim.b[buf].project_root) == "string" then
                    item.buffer_roots[name] = vim.b[buf].project_root
                end
            end
        end
        result[#result + 1] = item
    end
    return result
end

function M.restore(snapshot)
    tabs, closing, initializing = {}, {}, {}
    for index, tab in ipairs(api.nvim_list_tabpages()) do
        local item = snapshot[index] or {}
        tabs[tab] = {}
        vim.t[tab].project_root = type(item.project_root) == "string" and item.project_root or nil
        for _, name in ipairs(item.buffers or {}) do
            if type(name) == "string" and name:sub(1, 1) == "/" then
                local buf = vim.fn.bufadd(name)
                vim.bo[buf].buflisted = true
                vim.b[buf].project_root = (item.buffer_roots or {})[name]
                add(tab, buf)
            end
        end
        visible(tab)
    end
end

function M.setup()
    local group = api.nvim_create_augroup("TabBuffers", { clear = true })
    -- TabEnter initially exposes the previous buffer during :tabnew.
    -- Claim membership only after Neovim has finished creating the tab.
    api.nvim_create_autocmd("TabNew", {
        group = group,
        callback = function()
            initializing[api.nvim_get_current_tabpage()] = true
        end,
    })
    api.nvim_create_autocmd("TabNewEntered", {
        group = group,
        callback = function()
            local tab = api.nvim_get_current_tabpage()
            initializing[tab] = nil
            visible(tab)
        end,
    })
    api.nvim_create_autocmd({ "BufEnter", "BufWinEnter", "TabEnter", "BufFilePost" }, {
        group = group,
        callback = function()
            visible(api.nvim_get_current_tabpage())
        end,
    })
    api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
        group = group,
        callback = function(args)
            for tab, buffers in pairs(tabs) do
                tabs[tab] = vim.tbl_filter(function(buf)
                    return buf ~= args.buf
                end, buffers)
            end
        end,
    })
    api.nvim_create_autocmd("TabClosed", {
        group = group,
        callback = function()
            for tab in pairs(tabs) do
                if not api.nvim_tabpage_is_valid(tab) then
                    tabs[tab], closing[tab], initializing[tab] = nil, nil, nil
                end
            end
        end,
    })
    for _, tab in ipairs(api.nvim_list_tabpages()) do
        visible(tab)
    end
end

return M
