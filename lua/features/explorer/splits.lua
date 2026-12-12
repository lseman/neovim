-- Neovim's session commands omit every split size when a tab holds a window they
-- do not save, such as the explorer sidebar. These keep the sizes beside it.
local M = {}
local api = vim.api

local function resize(win, width, height)
    if api.nvim_win_resize then
        api.nvim_win_resize(win, width or -1, height or -1, {})
    elseif width then
        api.nvim_win_set_width(win, width)
    elseif height then
        api.nvim_win_set_height(win, height)
    end
end

-- The windows a session restores (named file buffers), in layout order.
local function editing_windows(tab)
    local windows = {}
    local function walk(node)
        if node[1] == "leaf" then
            local buf = api.nvim_win_get_buf(node[2])
            if vim.bo[buf].buftype == "" and api.nvim_buf_get_name(buf) ~= "" then
                windows[#windows + 1] = node[2]
            end
        else
            for _, child in ipairs(node[2]) do
                walk(child)
            end
        end
    end
    walk(vim.fn.winlayout(api.nvim_tabpage_get_number(tab)))
    return windows
end

-- The size of the rectangle those windows cover.
local function area(windows)
    local top, left, bottom, right = math.huge, math.huge, 0, 0
    for _, win in ipairs(windows) do
        local position = api.nvim_win_get_position(win)
        top, left = math.min(top, position[1]), math.min(left, position[2])
        bottom = math.max(bottom, position[1] + api.nvim_win_get_height(win))
        right = math.max(right, position[2] + api.nvim_win_get_width(win))
    end
    return right - left, bottom - top
end

function M.measure(tab)
    local windows = editing_windows(tab)
    if #windows < 2 then
        return nil
    end
    local width, height = area(windows)
    return {
        width = width,
        height = height,
        windows = vim.tbl_map(function(win)
            return {
                name = api.nvim_buf_get_name(api.nvim_win_get_buf(win)),
                width = api.nvim_win_get_width(win),
                height = api.nvim_win_get_height(win),
            }
        end, windows),
    }
end

--- Give the sidebar its saved width, then scale the saved split sizes to the room
--- beside it. Splits are left alone if the restored windows differ from the saved.
function M.apply(sidebar, sidebar_width, saved)
    if type(sidebar_width) == "number" and sidebar_width > 0 and sidebar_width < vim.o.columns then
        resize(sidebar, sidebar_width)
    end
    if type(saved) ~= "table" or type(saved.windows) ~= "table" then
        return
    end
    local windows = editing_windows(api.nvim_win_get_tabpage(sidebar))
    if #windows ~= #saved.windows then
        return
    end
    for index, win in ipairs(windows) do
        if api.nvim_buf_get_name(api.nvim_win_get_buf(win)) ~= saved.windows[index].name then
            return
        end
    end
    local width, height = area(windows)
    local fixed = vim.wo[sidebar].winfixwidth
    vim.wo[sidebar].winfixwidth = true
    -- A second pass settles windows disturbed by resizing their neighbours.
    for _ = 1, 2 do
        for index, win in ipairs(windows) do
            local size = saved.windows[index]
            if size.width < saved.width then
                resize(win, math.max(1, math.floor(size.width * width / saved.width + 0.5)))
            end
            if size.height < saved.height then
                resize(win, nil, math.max(1, math.floor(size.height * height / saved.height + 0.5)))
            end
        end
    end
    vim.wo[sidebar].winfixwidth = fixed
end

return M
