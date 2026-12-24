local api = vim.api
local tabs = require "editor.buffers.tabs"

local function picker_tab(filter)
    if filter and filter.current_win and api.nvim_win_is_valid(filter.current_win) then
        return api.nvim_win_get_tabpage(filter.current_win)
    end
    return api.nvim_get_current_tabpage()
end

return function()
    return {
        title = "Buffers in this tab",
        filter = {
            filter = function(item, filter)
                return vim.tbl_contains(tabs.list(picker_tab(filter)), item.buf)
            end,
        },
        actions = {
            bufdelete = function(picker)
                local tab = picker_tab(picker:filter())
                picker.preview:reset()
                for _, item in ipairs(picker:selected({ fallback = true })) do
                    if item.buf then
                        tabs.close(item.buf, tab)
                    end
                end
                picker:refresh()
            end,
        },
    }
end
