-- Keep the original notebook object: unknown metadata and fields round-trip.
local M = {}
local uv = vim.uv
local revisions = setmetatable({}, { __mode = "k" })

-- JSON object key order is not stable across in-place undo/restoration.
function M.model_hash(data)
    local parts = {}
    local function encode(value)
        if type(value) ~= "table" then
            parts[#parts + 1] = vim.json.encode(value)
        elseif vim.islist(value) then
            parts[#parts + 1] = "["
            for i, entry in ipairs(value) do
                if i > 1 then
                    parts[#parts + 1] = ","
                end
                encode(entry)
            end
            parts[#parts + 1] = "]"
        else
            parts[#parts + 1] = "{"
            local keys = vim.tbl_keys(value)
            table.sort(keys)
            for i, key in ipairs(keys) do
                if i > 1 then
                    parts[#parts + 1] = ","
                end
                parts[#parts + 1] = vim.json.encode(key) .. ":"
                encode(value[key])
            end
            parts[#parts + 1] = "}"
        end
    end
    encode(data)
    return vim.fn.sha256(table.concat(parts))
end

function M.revision(cell)
    return revisions[cell] or 0
end

function M.touch(cell)
    revisions[cell] = M.revision(cell) + 1
end

function M.text(value)
    if type(value) == "string" then
        return value
    end
    if type(value) == "table" then
        local parts = {}
        for _, part in ipairs(value) do
            assert(type(part) == "string", "notebook text contains a non-string value")
            parts[#parts + 1] = part
        end
        return table.concat(parts)
    end
    error "notebook text must be a string or a list of strings"
end

local function read(path)
    local fd, err = uv.fs_open(path, "r", 0)
    assert(fd, err)
    local stat = assert(uv.fs_fstat(fd))
    local data, failure = uv.fs_read(fd, stat.size, 0)
    uv.fs_close(fd)
    assert(data, failure)
    return data, stat
end

function M.validate(data)
    assert(type(data) == "table" and data.nbformat == 4, "Only Jupyter notebook format 4 is supported")
    assert(type(data.cells) == "table" and vim.islist(data.cells), "Notebook cells must be a list")
    assert(type(data.metadata) == "table", "Notebook metadata must be an object")
    for index, cell in ipairs(data.cells) do
        assert(type(cell) == "table", "Invalid cell " .. index)
        assert(vim.tbl_contains({ "code", "markdown", "raw" }, cell.cell_type), "Invalid cell type at " .. index)
        M.text(cell.source)
        assert(type(cell.metadata) == "table", "Invalid cell metadata at " .. index)
        if cell.cell_type == "code" then
            assert(type(cell.outputs) == "table" and vim.islist(cell.outputs), "Invalid cell outputs at " .. index)
        end
    end
    return data
end

function M.load(path, max_bytes)
    path = vim.fn.fnamemodify(path, ":p")
    path = uv.fs_realpath(path) or path
    local stat = assert(uv.fs_stat(path), "Notebook file does not exist: " .. path)
    assert(stat.type == "file", "Notebook path must be a file")
    assert(stat.size <= (max_bytes or 32 * 1024 * 1024), "Notebook exceeds the configured file size limit")
    local raw = read(path)
    local data = vim.json.decode(raw)
    M.validate(data)
    return {
        path = path,
        data = data,
        fingerprint = vim.fn.sha256(raw),
        dirty = false,
        saved_model = M.model_hash(data),
    }
end

function M.language(doc)
    return (doc.data.metadata.language_info or {}).name or (doc.data.metadata.kernelspec or {}).language or "python"
end

function M.kernel(doc)
    return (doc.data.metadata.kernelspec or {}).name or "python3"
end

function M.set_source(doc, index, source)
    local cell = assert(doc.data.cells[index], "Cell no longer exists")
    if M.text(cell.source) == source then
        return false
    end
    cell.source = source
    if cell.cell_type == "code" then
        cell.outputs, cell.execution_count = {}, vim.NIL
    end
    M.touch(cell)
    doc.dirty = true
    return true
end

function M.check_dirty(doc)
    doc.dirty = M.model_hash(doc.data) ~= doc.saved_model
end

function M.save(doc)
    local current, stat = read(doc.path)
    assert(vim.fn.sha256(current) == doc.fingerprint, "Notebook changed on disk; reopen it before saving")
    local encoded = vim.json.encode(doc.data) .. "\n"
    local temporary = doc.path .. ".notebook-" .. vim.fn.getpid() .. "-" .. tostring(uv.hrtime())
    local fd, err = uv.fs_open(temporary, "wx", stat.mode % 512)
    assert(fd, err)
    local ok, failure = pcall(function()
        local offset = 0
        while offset < #encoded do
            local count = assert(uv.fs_write(fd, encoded:sub(offset + 1), offset))
            assert(count > 0, "Unable to write notebook")
            offset = offset + count
        end
        assert(uv.fs_fsync(fd))
        uv.fs_close(fd)
        fd = nil
        -- Check again after staging; never overwrite an external edit silently.
        local latest = read(doc.path)
        assert(vim.fn.sha256(latest) == doc.fingerprint, "Notebook changed while saving")
        assert(uv.fs_rename(temporary, doc.path))
    end)
    if fd then
        uv.fs_close(fd)
    end
    if not ok then
        uv.fs_unlink(temporary)
        error(failure)
    end
    doc.fingerprint, doc.dirty = vim.fn.sha256(encoded), false
    doc.saved_model = M.model_hash(doc.data)
end

return M
