-- The explorer sidebar: opening it, keeping it out of the way of quitting, and
-- carrying it through session restore.
local M = {}
local api = vim.api
local session = require "features.explorer.session"

local function explorers(all_tabs)
    return Snacks.picker.get({ source = "explorer", tab = not all_tabs })
end

-- Close the windows now: a pending close would still count while Neovim quits.
local function close(pickers)
    for _, picker in ipairs(pickers) do
        local layout = picker.layout
        picker:close()
        layout:close()
    end
end

--- Show the sidebar for `cwd` (default: the project root) without leaving the current window.
function M.open(cwd)
    if #explorers() == 0 then
        Snacks.explorer({ cwd = cwd or require("editor.root").get(), enter = false })
    end
end

-- Quitting the last editing window should leave Neovim, not strand it in the sidebar.
local function before_quit()
    local pickers = explorers()
    if #pickers == 0 then
        return
    end
    local current = api.nvim_get_current_win()
    local sidebar = {}
    for _, picker in ipairs(pickers) do
        sidebar[picker.layout.root.win] = true
    end
    for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
        local docked = api.nvim_win_get_config(win).relative == ""
        -- Quitting a float or the sidebar itself, or another window remains.
        if (win == current and (sidebar[win] or not docked)) or (win ~= current and docked and not sidebar[win]) then
            return
        end
    end
    -- The session saved on exit must still record the sidebar as open.
    session.remember()
    local cwd = pickers[1]:cwd()
    close(pickers)
    -- Unsaved changes or a cancelled confirmation keep the window: restore the
    -- sidebar once the command is over. Waiting for SafeState, rather than the next
    -- event loop turn, ignores writes that wait on a formatter in the middle of :wq.
    api.nvim_create_autocmd("SafeState", {
        once = true,
        callback = function()
            vim.schedule(function()
                session.forget()
                if vim.v.exiting == vim.NIL and api.nvim_win_is_valid(current) then
                    M.open(cwd)
                end
            end)
        end,
    })
end

function M.setup()
    local group = api.nvim_create_augroup("ConfigExplorerSidebar", { clear = true })
    local reopen = false
    require("editor.sessions").register("explorer", session.snapshot)
    api.nvim_create_autocmd("QuitPre", { group = group, nested = true, callback = before_quit })
    api.nvim_create_autocmd("TabEnter", { group = group, callback = vim.schedule_wrap(session.show) })
    -- Restoring a session replaces every window, including the sidebar.
    api.nvim_create_autocmd("User", {
        group = group,
        pattern = "WorkspaceLoadPre",
        callback = function()
            local open = explorers(true)
            reopen = #open > 0
            close(open)
        end,
    })
    api.nvim_create_autocmd("User", {
        group = group,
        pattern = "WorkspaceLoadPost",
        callback = function(args)
            local saved = args.data and args.data.state and args.data.state.explorer
            vim.schedule(function()
                -- Sessions saved without explorer state keep the previous visibility.
                if not session.restore(saved) and reopen then
                    M.open()
                end
            end)
        end,
    })
end

return M
