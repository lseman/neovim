-- The explorer's part of a workspace session: which tabs show the sidebar, its
-- root, filters, and width, the expanded folders, and the split sizes beside it.
local M = {}
local api = vim.api
local splits = require "features.explorer.splits"
local pending = {} -- Saved sidebars of tabs that have not been visited yet.
local remembered -- Sidebars captured before quitting closed them.

local function is_directory(path)
    return type(path) == "string" and vim.fn.isdirectory(path) == 1
end

local function sidebars()
    local by_tab = {}
    for tab, settings in pairs(pending) do
        by_tab[tab] = settings
    end
    for _, picker in ipairs(Snacks.picker.get({ source = "explorer", tab = false })) do
        local win = picker.layout.root and picker.layout.root.win
        if win and api.nvim_win_is_valid(win) then
            local tab = api.nvim_win_get_tabpage(win)
            by_tab[tab] = {
                cwd = picker:cwd(),
                hidden = picker.opts.hidden,
                ignored = picker.opts.ignored,
                width = api.nvim_win_get_width(win),
                splits = splits.measure(tab),
            }
        end
    end
    local result = {}
    for index, tab in ipairs(api.nvim_list_tabpages()) do
        if by_tab[tab] then
            local entry = vim.deepcopy(by_tab[tab])
            entry.tab = index
            result[#result + 1] = entry
        end
    end
    return result
end

-- Folders open on screen under `roots`; a collapsed folder's contents are not kept.
local function expanded(roots)
    local tree = require "snacks.explorer.tree"
    local found = {}
    local function walk(node)
        for _, child in pairs(node.children) do
            if child.dir and child.open then
                found[child.path] = true
                walk(child)
            end
        end
    end
    for root in pairs(roots) do
        if is_directory(root) then
            walk(tree:find(root))
        end
    end
    local result = vim.tbl_keys(found)
    table.sort(result)
    return result
end

function M.snapshot(root)
    local open = remembered or sidebars()
    local roots = { [root] = true }
    for _, settings in ipairs(open) do
        roots[settings.cwd] = true
    end
    return { sidebars = open, expanded = expanded(roots) }
end

--- Keep the current sidebars for a save that happens after they are closed.
function M.remember()
    remembered = sidebars()
end

function M.forget()
    remembered = nil
end

--- Open the current tab's saved sidebar, if it is still waiting.
function M.show()
    local tab = api.nvim_get_current_tabpage()
    local settings = pending[tab]
    if not settings then
        return
    end
    pending[tab] = nil
    if #Snacks.picker.get({ source = "explorer" }) == 0 then
        Snacks.explorer({
            cwd = settings.cwd,
            hidden = settings.hidden,
            ignored = settings.ignored,
            enter = false,
            on_show = function(picker)
                -- Opening the sidebar equalizes the splits, so size them afterwards.
                vim.schedule(function()
                    local sidebar = not picker.closed and picker.layout.root.win
                    if sidebar and api.nvim_win_is_valid(sidebar) then
                        splits.apply(sidebar, settings.width, settings.splits)
                    end
                end)
            end,
        })
    end
end

--- Apply saved explorer state. Returns false when the session carries none.
function M.restore(saved)
    pending = {}
    if type(saved) ~= "table" or type(saved.sidebars) ~= "table" then
        return false
    end
    local tree = require "snacks.explorer.tree"
    for _, directory in ipairs(type(saved.expanded) == "table" and saved.expanded or {}) do
        if is_directory(directory) then
            tree:open(directory)
        end
    end
    local tabs = api.nvim_list_tabpages()
    for _, settings in ipairs(saved.sidebars) do
        if type(settings) == "table" and tabs[settings.tab] and is_directory(settings.cwd) then
            pending[tabs[settings.tab]] = vim.deepcopy(settings)
        end
    end
    M.show()
    return true
end

return M
