-- Own session lifecycle while the store owns native commands and persistence.
local M = {}
local api = vim.api
local store = require "editor.sessions.store"
local enabled, loading, workspace = true, false, nil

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
    local snapshot = require("editor.tab_buffers").snapshot()
    local count = 0
    for _, tab in ipairs(snapshot) do
        count = count + #tab.buffers
    end
    if count == 0 then
        return false
    end
    local root = workspace or require("editor.root").get()
    local ok, err = store.write(root, snapshot)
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
    if require("editor.buffer").has_modified() then
        vim.notify("Save or discard modified buffers before restoring a session.", vim.log.levels.WARN)
        return false
    end
    local item = opts.item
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
        require("editor.tab_buffers").restore(item.metadata.tabs)
        workspace = item.metadata.root
        api.nvim_exec_autocmds("User", { pattern = "WorkspaceLoadPost" })
    end)
    loading = false
    if not ok then
        vim.notify("Session restore failed: " .. tostring(err), vim.log.levels.ERROR)
        return false
    end
    enabled = true
    return true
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
