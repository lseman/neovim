-- Renderers read strings; filesystem discovery and Python RPC run on events.
local M = {}
local api = vim.api
local cache, pending = {}, {}
local molten_started = false

local function target(buf)
    if buf and buf ~= 0 then
        return buf
    end
    local win = vim.g.statusline_winid
    return win and api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) or api.nvim_get_current_buf()
end

local function basename(path)
    return path and path ~= "" and vim.fs.basename(path) or nil
end

local function environment(buf)
    local saved = vim.b[buf].python_project_context
    local venv = saved and saved.venv
    local name = api.nvim_buf_get_name(buf)
    if not venv and vim.bo[buf].buftype == "" and not name:match "^%w+://" then
        local dir = name ~= "" and vim.fs.dirname(name) or vim.fn.getcwd()
        venv = require("features.python.environment").find(dir)
    end
    local label = basename(venv or vim.env.VIRTUAL_ENV) or vim.env.CONDA_DEFAULT_ENV or basename(vim.env.CONDA_PREFIX)
    return label and label ~= "" and (" " .. label) or ""
end

local function kernel(buf)
    -- Remote functions can be registered through FuncUndefined, so exists()
    -- is not a reliable readiness check. Lifecycle events gate the first RPC.
    if not molten_started then
        return ""
    end
    local ok, result = pcall(api.nvim_buf_call, buf, function()
        local status = require "molten.status"
        local kernels = status.kernels()
        if kernels and kernels ~= "" then
            return "󱓞 " .. kernels
        end
        return status.initialized() == "Molten" and "󱓞 Molten" or ""
    end)
    return ok and result or ""
end

function M.refresh(buf, fields)
    buf = buf and buf ~= 0 and buf or api.nvim_get_current_buf()
    fields = fields or { environment = true, kernel = true }
    local queued = pending[buf]
    pending[buf] = vim.tbl_extend("force", queued or {}, fields)
    if queued then
        return
    end
    vim.schedule(function()
        local requested = pending[buf]
        pending[buf] = nil
        if not requested or not api.nvim_buf_is_valid(buf) or not api.nvim_buf_is_loaded(buf) then
            return
        end
        local entry = cache[buf] or { environment = "", kernel = "" }
        local before = entry.environment .. "\0" .. entry.kernel
        if requested.environment then
            entry.environment = environment(buf)
        end
        if requested.kernel then
            entry.kernel = kernel(buf)
        end
        cache[buf] = entry
        if before ~= entry.environment .. "\0" .. entry.kernel then
            local lualine = package.loaded.lualine
            if lualine and type(lualine.refresh) == "function" then
                lualine.refresh({ place = { "statusline" } })
            end
        end
    end)
end

local function refresh_all(fields)
    local buffers = {}
    for buf in pairs(cache) do
        buffers[buf] = true
    end
    for _, win in ipairs(api.nvim_list_wins()) do
        buffers[api.nvim_win_get_buf(win)] = true
    end
    for buf in pairs(buffers) do
        M.refresh(buf, fields)
    end
end

function M.environment(buf)
    return (cache[target(buf)] or {}).environment or ""
end

function M.kernel(buf)
    return (cache[target(buf)] or {}).kernel or ""
end

function M.setup()
    local group = api.nvim_create_augroup("StatuslineCache", { clear = true })
    api.nvim_create_autocmd({ "BufEnter", "BufWinEnter", "BufFilePost", "BufWritePost", "CmdlineLeave" }, {
        group = group,
        callback = function(args)
            M.refresh(args.buf)
        end,
    })
    api.nvim_create_autocmd({ "DirChanged", "FocusGained", "TermClose", "TermLeave" }, {
        group = group,
        callback = function()
            refresh_all()
        end,
    })
    api.nvim_create_autocmd("User", {
        group = group,
        pattern = { "MoltenInitPost", "MoltenKernelReady", "MoltenBufferAttached", "MoltenDeinitPost" },
        callback = function()
            molten_started = true
            refresh_all({ kernel = true })
        end,
    })
    api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
        group = group,
        callback = function(args)
            cache[args.buf], pending[args.buf] = nil, nil
        end,
    })
    refresh_all()
end

return M
