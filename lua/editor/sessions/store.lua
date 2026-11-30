-- Atomic bundles keep native session commands and hidden tab membership together.
local M = {}
local api = vim.api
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
    if type(value.state) ~= "table" then
        value.state = nil -- Optional extension data never invalidates a session.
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

-- mkdir() fails if another instance creates part of the path at the same moment,
-- so retry: each attempt starts from what exists by then.
local function ensure_directory()
    local created, err
    for _ = 1, 10 do
        created, err = pcall(vim.fn.mkdir, directory, "p")
        if created then
            return
        end
    end
    error(err)
end

function M.write(root, snapshot, state)
    local metadata, name = location(root)
    local unique = metadata .. "." .. vim.fn.getpid() .. "." .. string.format("%.0f", vim.uv.hrtime())
    local temporary, bundle = unique .. ".vim", unique .. ".tmp"
    local original = vim.o.sessionoptions
    local previous_session = vim.v.this_session
    -- No terminal jobs, Lua/global state, or plugin-local options are replayed.
    vim.o.sessionoptions = "buffers,curdir,folds,tabpages,winsize,winpos"
    local ok, err = pcall(function()
        ensure_directory()
        api.nvim_cmd({ cmd = "mksession", bang = true, args = { temporary } }, {})
        -- Publish native commands and tab metadata together, with a single rename.
        -- Unique staging paths keep simultaneous editor instances independent.
        local data = {
            version = 2,
            root = root,
            branch = name,
            updated = os.time(),
            tabs = snapshot,
            state = state,
            session = vim.fn.readfile(temporary),
        }
        assert(vim.fn.writefile({ vim.json.encode(data) }, bundle) == 0)
        assert(vim.uv.fs_rename(bundle, metadata))
    end)
    vim.o.sessionoptions = original
    vim.v.this_session = previous_session
    vim.fn.delete(temporary)
    vim.fn.delete(bundle)
    return ok, err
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

function M.find(root)
    return read_item(location(root))
end

function M.restore(item)
    local temporary, previous_session
    local ok, err = pcall(function()
        local source = item.file
        if item.metadata.version == 2 then
            temporary = vim.fn.tempname() .. ".vim"
            assert(vim.fn.writefile(item.metadata.session, temporary) == 0)
            source, previous_session = temporary, vim.v.this_session
        end
        api.nvim_cmd({ cmd = "source", args = { source } }, {})
    end)
    if temporary then
        vim.fn.delete(temporary)
        if previous_session ~= nil then
            vim.v.this_session = previous_session
        end
    end
    return ok, err
end

return M
