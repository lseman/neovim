-- Moves files and directories without overwriting anything or discarding edits.
local M = {}
local api, uv = vim.api, vim.uv

-- Resolve symlinked parents, but keep a final symlink as the thing being moved.
local function resolve(path)
    path = vim.fs.normalize(path)
    local parent = uv.fs_realpath(vim.fs.dirname(path))
    return parent and vim.fs.joinpath(parent, vim.fs.basename(path)) or path
end

-- The part of `path` below `root` ("" for the root itself), or nil when outside it.
local function below(path, root)
    if path == root then
        return ""
    end
    return vim.startswith(path, root .. "/") and path:sub(#root + 1) or nil
end

local function buffers_under(root)
    local found = {}
    root = resolve(root)
    for _, buf in ipairs(api.nvim_list_bufs()) do
        local name = api.nvim_buf_get_name(buf)
        if vim.bo[buf].buftype == "" and name ~= "" then
            local suffix = below(resolve(name), root)
            if suffix then
                found[#found + 1] = { buf = buf, suffix = suffix }
            end
        end
    end
    return found
end

--- Validate moving `paths` into the directory `target`. Nothing is moved unless
--- every path can be: returns the moves, or nil and the reason to refuse.
function M.plan(paths, target)
    target = vim.fs.normalize(target)
    local stat = uv.fs_stat(target)
    if not stat or stat.type ~= "directory" then
        return nil, target .. " is not a directory"
    end
    local sources = vim.tbl_map(vim.fs.normalize, paths)
    table.sort(sources)
    local moves, claimed, roots = {}, {}, {}
    for _, from in ipairs(sources) do
        -- A selected directory already carries the selected entries inside it.
        local nested = vim.iter(roots):any(function(root)
            return below(from, root) ~= nil
        end)
        if not nested then
            roots[#roots + 1] = from
            local name = vim.fs.basename(from)
            local to = vim.fs.joinpath(target, name)
            if not uv.fs_lstat(from) then
                return nil, name .. " no longer exists"
            end
            if below(resolve(target), resolve(from)) then
                return nil, "cannot move " .. name .. " into itself"
            end
            if resolve(from) ~= resolve(to) then
                if claimed[to] or uv.fs_lstat(to) then
                    return nil, name .. " already exists in the destination"
                end
                for _, item in ipairs(buffers_under(from)) do
                    if vim.bo[item.buf].modified then
                        return nil, "save " .. vim.fs.basename(api.nvim_buf_get_name(item.buf)) .. " first"
                    end
                end
                claimed[to] = true
                moves[#moves + 1] = { from = from, to = to }
            end
        end
    end
    return moves
end

-- Keep the buffer (and with it windows and tab membership) while changing its file.
local function retarget(buf, path)
    local old = api.nvim_buf_get_name(buf)
    local loaded = api.nvim_buf_is_loaded(buf)
    local views = {}
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        views[win] = api.nvim_win_call(win, vim.fn.winsaveview)
    end
    -- Close the old document in language servers; reloading attaches the new one.
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
        vim.lsp.buf_detach_client(buf, client.id)
    end
    api.nvim_buf_set_name(buf, path)
    -- Renaming leaves an alternate buffer behind under the old name.
    for _, other in ipairs(api.nvim_list_bufs()) do
        if other ~= buf and api.nvim_buf_get_name(other) == old and not api.nvim_buf_is_loaded(other) then
            api.nvim_buf_delete(other, { force = true })
        end
    end
    if loaded then
        api.nvim_buf_call(buf, function()
            vim.cmd "silent keepalt edit!"
        end)
        for win, view in pairs(views) do
            api.nvim_win_call(win, function()
                vim.fn.winrestview(view)
            end)
        end
    end
end

--- Perform one planned move, letting language servers update imports.
function M.move(from, to)
    local moved, reason = false, nil
    local function rename()
        local affected = buffers_under(from)
        -- Planning refused unsaved buffers, so any change now is a server's import update.
        for _, item in ipairs(affected) do
            if vim.bo[item.buf].modified then
                api.nvim_buf_call(item.buf, function()
                    vim.cmd "silent noautocmd write"
                end)
            end
        end
        if uv.fs_lstat(to) then
            reason = "destination already exists"
            return
        end
        moved, reason = uv.fs_rename(from, to)
        if moved then
            for _, item in ipairs(affected) do
                retarget(item.buf, to .. item.suffix)
            end
        end
    end
    require("snacks.rename").on_rename_file(from, to, rename)
    return moved == true, reason
end

return M
