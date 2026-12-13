-- Renderers read strings; environment discovery and notebook queries run on events.
local M = {}
local api = vim.api
local cache, pending, task_cache = {}, {}, {}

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
    local notebook = vim.b[buf].notebook_view and package.loaded.notebook
    local session = notebook and notebook.state(buf)
    local name = session and session.doc and session.doc.path or api.nvim_buf_get_name(buf)
    if not venv and (session or vim.bo[buf].buftype == "") and not name:match "^%w[%w+.-]*://" then
        local dir = name ~= "" and vim.fs.dirname(name) or vim.fn.getcwd()
        venv = require("features.python.environment").find(dir)
    end
    local label = basename(venv or vim.env.VIRTUAL_ENV) or vim.env.CONDA_DEFAULT_ENV or basename(vim.env.CONDA_PREFIX)
    return label and label ~= "" and (" " .. label) or ""
end

local function kernel(buf)
    local notebook = package.loaded.notebook
    local state = notebook and notebook.state(buf)
    if not state or not state.worker or state.worker.closed then
        return ""
    end
    return "󱓞 " .. (state.kernel_name or "kernel")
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

function M.task()
    local win = vim.g.statusline_winid or api.nvim_get_current_win()
    return task_cache[win] or ""
end

local function refresh_tasks()
    task_cache = {}
    local tasks = package.loaded["editor.tasks"]
    if tasks and tasks.running() then
        for _, win in ipairs(api.nvim_list_wins()) do
            task_cache[win] = api.nvim_win_call(win, function()
                return tasks.status(require("editor.root").get())
            end)
        end
    end
    local lualine = package.loaded.lualine
    if lualine and type(lualine.refresh) == "function" then
        lualine.refresh({ place = { "statusline" } })
    end
end

function M.setup()
    local group = api.nvim_create_augroup("StatuslineCache", { clear = true })
    api.nvim_create_autocmd({ "BufEnter", "WinEnter", "TabEnter", "DirChanged", "LspAttach", "LspDetach" }, {
        group = group,
        callback = refresh_tasks,
    })
    api.nvim_create_autocmd("User", {
        group = group,
        pattern = { "ProjectTaskChanged", "ProjectRootChanged" },
        callback = refresh_tasks,
    })
    refresh_tasks()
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
        pattern = "NotebookKernelChanged",
        callback = function()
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
