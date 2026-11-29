-- Disk-backed palettes sampled in a child Neovim, never in the live editor.
local M = {}
local ui = require "config.ui"
local record = { palettes = {} }
local fallback, notify, pending
local cache_dir = vim.fs.joinpath(vim.fn.stdpath "cache", "theme-picker")
local keys = { "bg", "fg", "red", "orange", "yellow", "green", "cyan", "blue", "purple" }

local function read(path)
    local ok, value = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
    end)
    return ok and type(value) == "table" and value or nil
end

local function valid(palette)
    if type(palette) ~= "table" then
        return false
    end
    for _, key in ipairs(keys) do
        if type(palette[key]) ~= "string" or not palette[key]:match "^#%x%x%x%x%x%x$" then
            return false
        end
    end
    return true
end

local function signature(paths)
    local parts = { "palette-v1", tostring(vim.version()), vim.o.background }
    local providers = {}
    for _, path in ipairs(paths) do
        for _, file in ipairs(vim.fn.globpath(path, "colors/*", false, true)) do
            local name = vim.fn.fnamemodify(file, ":t:r")
            providers[name] = providers[name] or path
        end
    end
    -- Lazy's plugin iteration order can differ between processes. Only the
    -- precedence of competing colorscheme providers affects palette identity.
    for _, name in ipairs(vim.fn.sort(vim.tbl_keys(providers))) do
        parts[#parts + 1] = name .. ":" .. providers[name]
    end
    for _, path in ipairs(vim.fn.sort(vim.deepcopy(paths))) do
        parts[#parts + 1] = path
        for _, file in ipairs(vim.fn.globpath(path, "colors/*", false, true)) do
            local stat = vim.uv.fs_stat(file)
            if stat then
                parts[#parts + 1] = file .. ":" .. stat.size .. ":" .. stat.mtime.sec .. ":" .. stat.mtime.nsec
            end
        end
    end
    for _, source in ipairs({ "lua/config/ui.lua", "lua/config/highlight.lua", "lua/theme_picker/sample.lua" }) do
        for _, file in ipairs(vim.api.nvim_get_runtime_file(source, false)) do
            parts[#parts + 1] = table.concat(vim.fn.readfile(file), "\n")
            local lock = vim.fs.joinpath(vim.fn.fnamemodify(file, ":h:h:h"), "lazy-lock.json")
            if vim.fn.filereadable(lock) == 1 then
                parts[#parts + 1] = table.concat(vim.fn.readfile(lock), "\n")
            end
        end
    end
    return vim.fn.sha256(table.concat(parts, "\0"))
end

local function cleanup(job)
    vim.fn.delete(job.request)
    vim.fn.delete(job.output)
end

local function stop()
    if pending then
        if pending.process then
            pending.process:kill(15)
        end
        cleanup(pending)
        pending = nil
    end
end

function M.prepare(names, extra_paths, callback)
    notify = callback
    fallback = ui.palette()
    local paths, seen = {}, {}
    for _, path in
        ipairs(vim.list_extend(vim.api.nvim_list_runtime_paths(), vim.fn.sort(vim.deepcopy(extra_paths or {}))))
    do
        if not seen[path] then
            paths[#paths + 1], seen[path] = path, true
        end
    end
    local fingerprint = signature(paths)
    local cache_file = vim.fs.joinpath(cache_dir, "palettes-" .. vim.o.background .. ".json")
    if record.signature ~= fingerprint then
        stop()
        local saved = read(cache_file)
        record = { signature = fingerprint, palettes = {} }
        if saved and saved.signature == fingerprint and type(saved.palettes) == "table" then
            for name, palette in pairs(saved.palettes) do
                if valid(palette) then
                    record.palettes[name] = palette
                end
            end
        end
    end
    local missing = vim.tbl_filter(function(name)
        return not record.palettes[name]
    end, names)
    if #missing == 0 or pending then
        return
    end

    local job = { request = vim.fn.tempname(), output = vim.fn.tempname() }
    vim.fn.writefile(
        { vim.json.encode({ paths = paths, names = missing, background = vim.o.background }) },
        job.request
    )
    local worker = vim.api.nvim_get_runtime_file("lua/theme_picker/sample.lua", false)[1]
    pending = job
    local started, process = pcall(
        vim.system,
        { vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-l", worker, job.request, job.output },
        { timeout = 15000, text = true },
        function(result)
            vim.schedule(function()
                if pending ~= job then
                    cleanup(job)
                    return
                end
                pending = nil
                local sampled = result.code == 0 and read(job.output) or nil
                cleanup(job)
                if sampled then
                    for _, name in ipairs(missing) do
                        if valid(sampled[name]) then
                            record.palettes[name] = sampled[name]
                        end
                    end
                    -- A cache failure must never prevent selecting a colorscheme.
                    pcall(function()
                        vim.fn.mkdir(cache_dir, "p")
                        local temporary = cache_file .. "." .. vim.fn.getpid()
                        vim.fn.writefile({ vim.json.encode(record) }, temporary)
                        assert(vim.uv.fs_rename(temporary, cache_file))
                    end)
                end
                if notify then
                    notify()
                end
            end)
        end
    )
    if not started then
        pending = nil
        cleanup(job)
        return
    end
    job.process = process
    vim.api.nvim_create_autocmd("VimLeavePre", {
        group = vim.api.nvim_create_augroup("ThemePaletteWorker", { clear = true }),
        once = true,
        callback = stop,
    })
end

function M.get(name)
    return record.palettes[name] or fallback or ui.palette()
end

function M.is_pending()
    return pending ~= nil
end

function M.detach()
    notify = nil
end

function M.invalidate()
    stop()
    record = { palettes = {} }
    for _, background in ipairs({ "dark", "light" }) do
        vim.fn.delete(vim.fs.joinpath(cache_dir, "palettes-" .. background .. ".json"))
    end
end

return M
