-- Own session lifecycle while the store owns native commands and persistence.
local M = {}
local api = vim.api
local store = require "editor.sessions.store"
local enabled, loading, workspace = true, false, nil
local providers = {}

--- Add extra state to saved sessions. `snapshot(root)` must return JSON-compatible
--- data, which `User WorkspaceLoadPost` hands back as `data.state[name]`.
function M.register(name, snapshot)
    providers[name] = snapshot
end

local function extensions(root)
    local state = {}
    for name, snapshot in pairs(providers) do
        local ok, value = pcall(snapshot, root)
        if ok then
            state[name] = value
        else
            vim.notify("Session state " .. name .. " was not saved: " .. tostring(value), vim.log.levels.WARN)
        end
    end
    return state
end

function M.save(opts)
    opts = opts or {}
    if loading or (not enabled and not opts.explicit) then
        return false
    end
    if
        not opts.explicit
        and (
            vim.g.workspace_session_autosave == false
            or (#api.nvim_list_uis() == 0 and vim.g.workspace_session_autosave ~= true)
        )
    then
        return false
    end
    local snapshot = require("editor.buffers.tabs").snapshot()
    local count = 0
    for _, tab in ipairs(snapshot) do
        count = count + #tab.buffers
    end
    if count == 0 then
        return false
    end
    local root = workspace or require("editor.root").get()
    local ok, err = store.write(root, snapshot, extensions(root))
    if not ok then
        vim.notify("Session save failed: " .. tostring(err), vim.log.levels.ERROR)
        return false
    end
    workspace = root
    if opts.explicit then
        enabled = true
        vim.notify("Saved workspace: " .. root, vim.log.levels.INFO)
    end
    return true
end

M.list = store.list

function M.load(opts)
    opts = opts or {}
    if require("editor.buffers").has_modified() then
        vim.notify("Save or discard modified buffers before restoring a session.", vim.log.levels.WARN)
        return false
    end
    local selected = opts.item or opts.last
    local item = opts.item or opts.current
    if not item and opts.last then
        item = M.list()[1]
    end
    if not item then
        item = store.find(require("editor.root").get())
    end
    if not item then
        vim.notify("No saved session found for this workspace.", vim.log.levels.INFO)
        return false
    end
    loading = true
    local ok, err = pcall(function()
        api.nvim_exec_autocmds("User", { pattern = "WorkspaceLoadPre" })
        local restored, message = store.restore(item)
        assert(restored, message)
        require("editor.buffers.tabs").restore(item.metadata.tabs)
        workspace = item.metadata.root
        api.nvim_exec_autocmds("User", {
            pattern = "WorkspaceLoadPost",
            data = { state = item.metadata.state or {} },
        })
    end)
    loading = false
    if not ok then
        vim.notify("Session restore failed: " .. tostring(err), vim.log.levels.ERROR)
        return false
    end
    enabled = not selected or store.branch(workspace) == item.metadata.branch
    if not enabled then
        vim.notify("Restored a different branch. Autosave paused until :SessionSave.", vim.log.levels.WARN)
    end
    return true
end

--- Restore the saved session for `root`. Returns nil when there is none,
--- false when restoring failed, and the session's metadata on success.
function M.restore_workspace(root, before_restore)
    local item = store.find(root)
    if not item then
        return nil
    end
    if before_restore then
        before_restore()
    end
    return M.load({ current = item }) and item.metadata
end

--- Save future sessions under `root`, whichever file is opened first.
function M.anchor(root)
    workspace = root
end

--- Turn autosave off without a message; saving or loading explicitly re-enables it.
function M.pause()
    enabled = false
end

function M.select()
    local items = M.list()
    if #items == 0 then
        return vim.notify("No saved sessions yet.", vim.log.levels.INFO)
    end
    vim.ui.select(items, {
        prompt = "Restore workspace",
        format_item = function(item)
            return item.label
        end,
    }, function(item)
        if item then
            M.load({ item = item })
        end
    end)
end

function M.stop()
    enabled = false
    vim.notify("Session autosave disabled for this editor instance.", vim.log.levels.INFO)
end

function M.setup()
    local group = api.nvim_create_augroup("WorkspaceSessions", { clear = true })
    local function anchor()
        local buf = api.nvim_get_current_buf()
        if not workspace and not loading and vim.bo[buf].buftype == "" and api.nvim_buf_get_name(buf) ~= "" then
            workspace = require("editor.root").get(buf)
        end
    end
    api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "BufEnter" }, { group = group, callback = anchor })
    api.nvim_create_autocmd("User", {
        group = group,
        pattern = "ProjectRootChanged",
        callback = function()
            if not loading then
                workspace = require("editor.root").get()
            end
        end,
    })
    api.nvim_create_autocmd("VimLeavePre", {
        group = group,
        callback = function()
            M.save()
        end,
    })
    api.nvim_create_user_command("SessionSave", function()
        M.save({ explicit = true })
    end, { desc = "Save workspace session and enable autosave" })
    api.nvim_create_user_command("SessionLoad", function()
        M.load()
    end, { desc = "Restore this project's session" })
    api.nvim_create_user_command("SessionLast", function()
        M.load({ last = true })
    end, { desc = "Restore the most recent workspace" })
    api.nvim_create_user_command("SessionSelect", M.select, { desc = "Choose a saved workspace" })
    api.nvim_create_user_command(
        "SessionStop",
        M.stop,
        { desc = "Disable session autosave until explicitly saving or restoring" }
    )
    anchor()
end

return M
