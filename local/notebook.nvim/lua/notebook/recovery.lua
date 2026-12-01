-- Session-owned, atomic checkpoints. Restoring data never starts a kernel or writes the notebook.
local M = {}
local api, uv = vim.api, vim.uv
local cells = require "notebook.cells"
local document = require "notebook.document"
local Session = {}
Session.__index = Session
local serial = 0

local function read(path, limit)
    local stat = uv.fs_stat(path)
    if not stat or stat.type ~= "file" or stat.size > limit then
        return nil
    end
    local fd = uv.fs_open(path, "r", 0)
    if not fd then
        return nil
    end
    local raw = uv.fs_read(fd, stat.size, 0)
    uv.fs_close(fd)
    if not raw then
        return nil
    end
    local ok, data = pcall(vim.json.decode, raw)
    return ok and data or nil
end

local function atomic(path, data, limit)
    local encoded = vim.json.encode(data)
    assert(not limit or #encoded <= limit, "Recovery checkpoint exceeds recovery_max_bytes")
    local temporary = path .. "." .. uv.hrtime() .. ".tmp"
    local fd = assert(uv.fs_open(temporary, "wx", 384))
    local ok, err = pcall(function()
        local offset = 0
        while offset < #encoded do
            local count = assert(uv.fs_write(fd, encoded:sub(offset + 1), offset))
            assert(count > 0, "Unable to write notebook recovery")
            offset = offset + count
        end
        assert(uv.fs_fsync(fd))
        uv.fs_close(fd)
        fd = nil
        assert(uv.fs_rename(temporary, path))
    end)
    if fd then
        uv.fs_close(fd)
    end
    if not ok then
        uv.fs_unlink(temporary)
        error(err)
    end
end

local function process_start(pid)
    local file = io.open("/proc/" .. pid .. "/stat", "r")
    if not file then
        return nil
    end
    local raw = file:read "*a"
    file:close()
    local rest = raw:match "^%d+ %(.+%) (.*)"
    return rest and vim.split(rest, " ", { trimempty = true })[20] or nil
end

local function alive(record)
    if record.closed == true then
        return false
    end
    if not record.pid or not uv.kill(record.pid, 0) then
        return false
    end
    local started = process_start(record.pid)
    return not started or not record.process_start or started == record.process_start
end

function Session:guard(callback)
    local ok, err = pcall(callback)
    if not ok and not self.warned then
        self.warned = true
        vim.notify("Notebook recovery could not be saved: " .. tostring(err), vim.log.levels.WARN)
    end
    return ok
end

local function model_path(directory, name, record)
    if type(record.model_name) ~= "string" then
        return nil
    end
    local base = name:sub(1, -6) .. "."
    if record.model_name:sub(1, #base) ~= base or not record.model_name:sub(#base + 1):match "^%d+%.model$" then
        return nil
    end
    return vim.fs.joinpath(directory, record.model_name)
end

local function remove_checkpoint(path)
    local directory, name = vim.fs.dirname(path), vim.fs.basename(path)
    local base = name:sub(1, -6) .. "."
    uv.fs_unlink(path)
    local scan = uv.fs_scandir(directory)
    if not scan then
        return
    end
    while true do
        local entry = uv.fs_scandir_next(scan)
        if not entry then
            break
        end
        if entry:sub(1, #base) == base and entry:sub(#base + 1):match "^%d+%.model$" then
            uv.fs_unlink(vim.fs.joinpath(directory, entry))
        end
    end
end

function Session:candidates()
    local found = {}
    local scanner = uv.fs_scandir(self.directory)
    if not scanner then
        return found
    end
    while true do
        local name = uv.fs_scandir_next(scanner)
        if not name then
            break
        end
        if name:sub(1, #self.prefix + 2) == self.prefix .. "--" and name:sub(-5) == ".json" then
            local path = vim.fs.joinpath(self.directory, name)
            if path ~= self.file then
                local record = read(path, self.limit)
                if
                    type(record) == "table"
                    and record.version == 1
                    and record.path == self.state.doc.path
                    and type(record.drafts) == "table"
                    and vim.islist(record.drafts)
                    and type(record.pid) == "number"
                    and record.pid > 0
                    and record.pid <= 2147483647
                    and record.pid % 1 == 0
                    and type(record.time) == "number"
                then
                    record.file, record.live = path, alive(record)
                    local sidecar = model_path(self.directory, name, record)
                    if not record.live and sidecar then
                        local model = read(sidecar, self.limit)
                        record.model = type(model) == "table" and model.path == record.path and model.data or nil
                    end
                    if
                        record.live and sidecar
                        or type(record.model) == "table" and pcall(document.validate, record.model)
                    then
                        record.compatible = record.base == self.state.doc.fingerprint
                            or record.base_model == self.state.doc.saved_model
                        found[#found + 1] = record
                    end
                end
            end
        end
    end
    table.sort(found, function(a, b)
        return a.time > b.time
    end)
    return found
end

function Session:preferences()
    local data = read(self.view_file, 2 * 1024 * 1024)
    return type(data) == "table" and data.version == 1 and data.path == self.state.doc.path and data or nil
end

function Session:remember_cursor()
    local state = self.state
    local buf = api.nvim_get_current_buf()
    local cursor = api.nvim_win_get_cursor(0)
    if buf == state.buf and #state.spans > 0 then
        local previous = require("notebook.render").cell_at(state.spans, cursor[1] - 1)
        local index = state.rendered_cells and cells.index(state.doc, state.rendered_cells[previous]) or previous
        index = math.min(index or previous, #state.doc.data.cells)
        if index < 1 then
            return
        end
        self.cursor = {
            cell = cells.reference(state.doc, index),
            offset = cursor[1] - 1 - state.spans[previous].start,
            col = cursor[2],
        }
    elseif state.editor_cells[buf] then
        local index = cells.index(state.doc, state.editor_cells[buf])
        if index then
            self.cursor =
                { cell = cells.reference(state.doc, index), line = cursor[1], col = cursor[2], editing = true }
        end
    end
end

function Session:view()
    local views = {}
    for index, view in pairs(self.state.output_views) do
        if self.state.doc.data.cells[index] and (view.collapsed or view.expanded) then
            views[#views + 1] = {
                cell = cells.reference(self.state.doc, index),
                collapsed = view.collapsed == true,
                expanded = view.expanded == true,
            }
        end
    end
    local outline = package.loaded["notebook.outline"]
    return {
        version = 1,
        path = self.state.doc.path,
        cursor = self.cursor,
        outputs = views,
        sections = outline and outline.capture(self.state) or {},
    }
end

local function now()
    local sec, usec = uv.gettimeofday()
    return sec + usec / 1000000
end

function Session:snapshot(closed)
    local drafts = {}
    for index, buf in pairs(self.state.edits) do
        if api.nvim_buf_is_valid(buf) and vim.bo[buf].modified and self.state.doc.data.cells[index] then
            local win = vim.fn.bufwinid(buf)
            drafts[#drafts + 1] = {
                cell = cells.reference(self.state.doc, index),
                source = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n"),
                cursor = win > 0 and api.nvim_win_get_cursor(win) or nil,
            }
        end
    end
    if not self.state.doc.dirty and #drafts == 0 then
        return nil
    end
    return {
        version = 1,
        path = self.state.doc.path,
        base = self.state.doc.fingerprint,
        base_model = self.state.doc.saved_model,
        model = self.state.doc.data,
        drafts = drafts,
        view = self:view(),
        pid = vim.fn.getpid(),
        process_start = self.started,
        time = now(),
        closed = closed == true,
    }
end

function Session:flush(closed)
    if self.closed then
        return
    end
    self:remember_cursor()
    self:guard(function()
        vim.fn.mkdir(self.directory, "p", 448)
        local record = self:snapshot(closed)
        if record then
            if self.model_dirty or not self.model_file then
                self.model_sequence = self.model_sequence + 1
                local next_file = self.file:sub(1, -6) .. "." .. self.model_sequence .. ".model"
                atomic(next_file, { path = record.path, data = record.model }, self.limit)
                if self.model_file then
                    self.retired_models[self.model_file] = true
                end
                self.model_file, self.model_dirty = next_file, false
            end
            record.model_name, record.model = vim.fs.basename(self.model_file), nil
            atomic(self.file, record, self.limit)
            for path in pairs(self.retired_models) do
                uv.fs_unlink(path)
            end
            self.retired_models = {}
        else
            remove_checkpoint(self.file)
            self.model_file, self.model_dirty = nil, true
        end
        for path in pairs(self.consumed) do
            remove_checkpoint(path)
        end
        self.consumed = {}
        atomic(self.view_file, self:view())
    end)
    self.pending_model, self.pending_view = false, false
end

function Session:changed(model_changed)
    if self.closed then
        return
    end
    if model_changed ~= false then
        self.model_dirty = true
    end
    if self.pending_model then
        return
    end
    self.pending_model = true
    vim.defer_fn(function()
        if not self.closed and self.pending_model then
            self:flush()
        end
    end, self.delay)
end

function Session:view_changed()
    if self.closed then
        return
    end
    self:remember_cursor()
    if self.pending_view then
        return
    end
    self.pending_view = true
    vim.defer_fn(function()
        if not self.closed and self.pending_view then
            self:guard(function()
                vim.fn.mkdir(self.directory, "p", 448)
                atomic(self.view_file, self:view())
            end)
            self.pending_view = false
        end
    end, self.delay)
end

function Session:watch(buf)
    api.nvim_buf_attach(buf, false, {
        on_lines = function()
            if self.closed then
                return true
            end
            self:changed(false)
        end,
        on_detach = function()
            self:changed(false)
        end,
    })
    api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "BufLeave" }, {
        buffer = buf,
        group = self.group,
        callback = function()
            self:view_changed()
        end,
    })
end

function Session:close()
    if self.closed then
        return
    end
    self:flush(true)
    self.closed = true
    pcall(api.nvim_del_augroup_by_id, self.group)
end

function Session:abandon()
    if self.closed then
        return
    end
    self:remember_cursor()
    self:guard(function()
        vim.fn.mkdir(self.directory, "p", 448)
        atomic(self.view_file, self:view())
        remove_checkpoint(self.file)
        for path in pairs(self.consumed) do
            remove_checkpoint(path)
        end
    end)
    self.closed = true
    pcall(api.nvim_del_augroup_by_id, self.group)
end

function Session:discard(record)
    assert(not record.live, "Another Neovim instance is still editing this recovery draft")
    remove_checkpoint(record.file)
end

function Session:consume(record)
    self.consumed[record.file] = true
    self:changed()
end

function Session:prepare(record)
    local data = document.validate(vim.deepcopy(record.model))
    local drafts = {}
    for _, draft in ipairs(record.drafts) do
        assert(type(draft) == "table" and type(draft.source) == "string", "Invalid recovery draft")
        local index = assert(cells.resolve({ data = data }, draft.cell), "Recovery draft cell is ambiguous")
        drafts[#drafts + 1] = { index = index, source = draft.source, cursor = draft.cursor }
    end
    return data, drafts
end

function Session:materialize(record)
    local data, drafts = self:prepare(record)
    local doc = { data = data }
    for _, draft in ipairs(drafts) do
        document.set_source(doc, draft.index, draft.source)
    end
    document.validate(data)
    return data
end

function Session:export(record, path)
    path = vim.fn.fnamemodify(path, ":p")
    assert(path ~= self.state.doc.path, "Export recovery to a different notebook path")
    local encoded = vim.json.encode(self:materialize(record)) .. "\n"
    local fd = assert(uv.fs_open(path, "wx", 384), "Recovery export already exists or cannot be created")
    local ok, err = pcall(function()
        local offset = 0
        while offset < #encoded do
            local count = assert(uv.fs_write(fd, encoded:sub(offset + 1), offset))
            assert(count > 0, "Unable to export recovered notebook")
            offset = offset + count
        end
        assert(uv.fs_fsync(fd))
    end)
    uv.fs_close(fd)
    if not ok then
        uv.fs_unlink(path)
        error(err)
    end
    return path
end

function M.attach(state, options)
    if options.recovery == false then
        return nil
    end
    serial = serial + 1
    local directory = options.recovery_dir or vim.fs.joinpath(vim.fn.stdpath "state", "notebook.nvim")
    local prefix = vim.fn.sha256(state.doc.path)
    local token = vim.fn.getpid() .. "-" .. uv.hrtime() .. "-" .. serial
    return setmetatable({
        state = state,
        directory = directory,
        prefix = prefix,
        file = vim.fs.joinpath(directory, prefix .. "--" .. token .. ".json"),
        view_file = vim.fs.joinpath(directory, prefix .. ".view.json"),
        group = api.nvim_create_augroup("NotebookRecovery" .. token, { clear = true }),
        model_dirty = true,
        model_sequence = 0,
        retired_models = {},
        consumed = {},
        started = process_start(vim.fn.getpid()),
        delay = options.recovery_delay or 1000,
        limit = options.recovery_max_bytes or 128 * 1024 * 1024,
    }, Session)
end

return M
