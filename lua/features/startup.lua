-- What a new editor instance shows, and whether it owns a workspace session.
-- Preferences: vim.g.explorer_on_startup and vim.g.workspace_session_autorestore.
local M = {}
local api = vim.api
local borrowed_filetypes = { gitcommit = true, gitrebase = true, man = true }

local function directory_argument()
    local argument = vim.fn.argc() == 1 and vim.fn.argv(0) or ""
    -- Oil renames a folder argument before VimEnter.
    argument = argument:gsub("^oil://", "")
    return argument ~= "" and vim.fn.isdirectory(argument) == 1 and vim.fn.fnamemodify(argument, ":p") or nil
end

local function temporary_file()
    if vim.fn.argc() ~= 1 or directory_argument() then
        return false
    end
    local path = vim.fn.fnamemodify(vim.fn.argv(0), ":p")
    path = vim.uv.fs_realpath(path) or path
    for _, directory in ipairs({ vim.uv.os_tmpdir(), "/var/tmp" }) do
        directory = vim.uv.fs_realpath(directory) or directory
        if vim.startswith(path, directory .. "/") then
            return true
        end
    end
    return false
end

--- "borrowed": another program is using the editor (commit messages, pagers,
--- diffs, pipes, command-line editing). "workspace": started in or on a folder.
--- "files": started to edit particular files.
function M.kind(from_stdin)
    if from_stdin or vim.wo.diff or borrowed_filetypes[vim.bo.filetype] then
        return "borrowed"
    end
    if api.nvim_buf_get_name(0):find("/.git/", 1, true) or temporary_file() then
        return "borrowed"
    end
    if
        vim.v.this_session == "" and (directory_argument() or (vim.fn.argc() == 0 and api.nvim_buf_get_name(0) == ""))
    then
        return "workspace"
    end
    return "files"
end

-- Discard a folder listing the session is about to replace. Oil loads it
-- asynchronously, and would otherwise finish on whichever file took its window.
local function discard_listing()
    local listing = api.nvim_get_current_buf()
    api.nvim_win_set_buf(0, api.nvim_create_buf(true, false))
    api.nvim_buf_delete(listing, { force = true })
end

--- Restore a folder's session, and let only folder starts overwrite it on exit.
--- Returns the kind of start and the restored session's metadata, if any.
function M.enter(from_stdin)
    local kind = M.kind(from_stdin)
    local sessions = require "editor.sessions"
    if kind ~= "workspace" then
        sessions.pause()
        return kind
    end
    local directory = directory_argument()
    if directory then
        vim.cmd.cd(vim.fn.fnameescape(directory))
    end
    -- Resolve from inside the folder: a directory buffer would resolve to its parent.
    local root = require("editor.root").get(vim.fs.joinpath(vim.fn.getcwd(), "__workspace__"))
    local restored
    if vim.g.workspace_session_autorestore ~= false then
        if directory and sessions.exists(root) then
            discard_listing()
        end
        restored = sessions.restore_workspace(root)
        if restored == false then
            -- Keep the saved session instead of overwriting it with a partial one.
            sessions.pause()
        end
    end
    sessions.anchor(root)
    return kind, restored or nil
end

function M.setup()
    local group = api.nvim_create_augroup("ConfigStartup", { clear = true })
    local from_stdin, kind, restored = false, nil, nil
    api.nvim_create_autocmd("StdinReadPre", {
        group = group,
        callback = function()
            from_stdin = true
        end,
    })
    -- Restore before UIEnter, so the dashboard sees the session instead of opening.
    api.nvim_create_autocmd("VimEnter", {
        group = group,
        once = true,
        nested = true, -- Restored files need their usual read and filetype events.
        callback = function()
            if #api.nvim_list_uis() > 0 then
                kind, restored = M.enter(from_stdin)
            end
        end,
    })
    api.nvim_create_autocmd("UIEnter", {
        group = group,
        once = true,
        callback = function()
            -- Scheduled so the dashboard and the first buffer settle beforehand.
            vim.schedule(function()
                kind = kind or M.kind(from_stdin)
                -- A restored session decides for itself whether the sidebar is open.
                local decided = restored and restored.state and restored.state.explorer
                if kind ~= "borrowed" and not decided and vim.g.explorer_on_startup ~= false then
                    require("features.explorer.sidebar").open(directory_argument())
                end
            end)
        end,
    })
end

return M
