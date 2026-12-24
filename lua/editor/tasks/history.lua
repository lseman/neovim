local M = {}
local history, recent = {}, {}

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, { title = "Project task" })
end

-- One private, atomically replaced history file per project avoids cross-project races.
local function history_path(root)
    return vim.fs.joinpath(vim.fn.stdpath "state", "tasks", vim.fn.sha256(root) .. ".json")
end

function M.remember(root, last)
    local items = recent[root] or {}
    for i, entry in ipairs(items) do
        if entry.command == last.command then
            table.remove(items, i)
            break
        end
    end
    table.insert(items, 1, last)
    items[21] = nil
    recent[root] = items
    history[root] = last
    local path = history_path(root)
    local temporary = path .. "." .. vim.fn.getpid() .. ".tmp"
    local ok, err = pcall(function()
        vim.fn.mkdir(vim.fs.dirname(path), "p", 448)
        assert(vim.fn.writefile({ vim.json.encode(last) }, temporary) == 0)
        assert(vim.uv.fs_chmod(temporary, 384))
        assert(vim.uv.fs_rename(temporary, path))
    end)
    if not ok then
        vim.fn.delete(temporary)
        notify("Could not save task history: " .. tostring(err), vim.log.levels.WARN)
    end
end

function M.previous(root)
    if history[root] then
        return history[root]
    end
    local ok, last = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(history_path(root)), "\n"))
    end)
    if ok and type(last) == "table" and type(last.command) == "string" and type(last.errorformat) == "string" then
        history[root] = last
        return last
    end
end

function M.list(root)
    return vim.deepcopy(recent[root] or { M.previous(root) })
end

return M
