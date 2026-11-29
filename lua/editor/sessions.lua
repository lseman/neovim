-- Atomic bundles keep native session commands and hidden tab membership together.
local M = {}
local api = vim.api
local enabled, loading, workspace = true, false, nil
local directory = vim.fs.joinpath(vim.fn.stdpath "state", "workspace-sessions")

local function branch(root)
    local result = vim.system({ "git", "-C", root, "symbolic-ref", "--short", "HEAD" }, { text = true, timeout = 1000 })
        :wait()
    if result.code == 0 then
        return vim.trim(result.stdout)
    end
    result = vim.system({ "git", "-C", root, "rev-parse", "--short", "HEAD" }, { text = true, timeout = 1000 }):wait()
    return result.code == 0 and ("detached-" .. vim.trim(result.stdout)) or "default"
end

local function location(root)
    local name = branch(root)
    local stem = vim.fs.joinpath(directory, vim.fn.sha256(root .. "\0" .. name))
    return stem .. ".json", name
end

local function read(file)
    local ok, value = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(file), "\n"))
    end)
    if
        not ok
        or type(value) ~= "table"
        or (value.version ~= 1 and value.version ~= 2)
        or type(value.root) ~= "string"
        or type(value.branch) ~= "string"
        or type(value.updated) ~= "number"
        or type(value.tabs) ~= "table"
    then
        return nil
    end
    if value.version == 2 then
        if type(value.session) ~= "table" or not vim.islist(value.session) or #value.session == 0 then
            return nil
        end
        for _, line in ipairs(value.session) do
            if type(line) ~= "string" then
                return nil
            end
        end
    end
    for _, tab in ipairs(value.tabs) do
        if
            type(tab) ~= "table"
            or type(tab.buffers) ~= "table"
            or type(tab.buffer_roots) ~= "table"
            or (tab.project_root ~= nil and type(tab.project_root) ~= "string")
        then
            return nil
        end
        for _, name in ipairs(tab.buffers) do
            if type(name) ~= "string" or name:sub(1, 1) ~= "/" then
                return nil
            end
        end
        for name, path in pairs(tab.buffer_roots) do
            if type(name) ~= "string" or type(path) ~= "string" then
                return nil
            end
        end
    end
    return value
end

local function read_item(file)
    local data = read(file)
    if not data then
        return nil
    end
    local source = data.version == 2 and file or file:gsub("%.json$", ".vim")
    if vim.fn.filereadable(source) == 1 then
        return { file = source, metadata = data, label = data.root .. " [" .. data.branch .. "]" }
    end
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
    local snapshot = require("editor.tab_buffers").snapshot()
    local count = 0
    for _, tab in ipairs(snapshot) do
        count = count + #tab.buffers
    end
    if count == 0 then
        return false
    end
    local root = workspace or require("editor.root").get()
    local metadata, name = location(root)
    local unique = metadata .. "." .. vim.fn.getpid() .. "." .. string.format("%.0f", vim.uv.hrtime())
    local temporary, bundle = unique .. ".vim", unique .. ".tmp"
    local original = vim.o.sessionoptions
    local previous_session = vim.v.this_session
    -- No terminal jobs, Lua/global state, or plugin-local options are replayed.
    vim.o.sessionoptions = "buffers,curdir,folds,tabpages,winsize,winpos"
    local ok, err = pcall(function()
        vim.fn.mkdir(directory, "p")
        api.nvim_cmd({ cmd = "mksession", bang = true, args = { temporary } }, {})
        -- Publish native commands and tab metadata together, with a single rename.
        -- Unique staging paths keep simultaneous editor instances independent.
        local data = {
            version = 2,
            root = root,
            branch = name,
            updated = os.time(),
            tabs = snapshot,
            session = vim.fn.readfile(temporary),
        }
        assert(vim.fn.writefile({ vim.json.encode(data) }, bundle) == 0)
        assert(vim.uv.fs_rename(bundle, metadata))
    end)
    vim.o.sessionoptions = original
    vim.v.this_session = previous_session
    vim.fn.delete(temporary)
    vim.fn.delete(bundle)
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

function M.list()
    local result = {}
    for _, file in ipairs(vim.fn.globpath(directory, "*.json", false, true)) do
        local saved = read_item(file)
        if saved then
            result[#result + 1] = saved
        end
    end
    table.sort(result, function(a, b)
        return (a.metadata.updated or 0) > (b.metadata.updated or 0)
    end)
    return result
end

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
        local metadata = location(require("editor.root").get())
        item = read_item(metadata)
    end
    if not item then
        vim.notify("No saved session found for this workspace.", vim.log.levels.INFO)
        return false
    end
    loading = true
    local temporary, previous_session
    local ok, err = pcall(function()
        api.nvim_exec_autocmds("User", { pattern = "WorkspaceLoadPre" })
        local source = item.file
        if item.metadata.version == 2 then
            temporary = vim.fn.tempname() .. ".vim"
            assert(vim.fn.writefile(item.metadata.session, temporary) == 0)
            source, previous_session = temporary, vim.v.this_session
        end
        api.nvim_cmd({ cmd = "source", args = { source } }, {})
        require("editor.tab_buffers").restore(item.metadata.tabs)
        workspace = item.metadata.root
        api.nvim_exec_autocmds("User", { pattern = "WorkspaceLoadPost" })
    end)
    if temporary then
        vim.fn.delete(temporary)
        if previous_session ~= nil then
            vim.v.this_session = previous_session
        end
    end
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
