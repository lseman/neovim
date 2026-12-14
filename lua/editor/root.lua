-- One root decision for tools; never changes Neovim's working directory.
local M = {}
local api = vim.api
M.markers = {
    ".git",
    "pyproject.toml",
    "pytest.ini",
    "ty.toml",
    "setup.py",
    "setup.cfg",
    "_quarto.yml",
    "_quarto.yaml",
    "package.json",
    "Cargo.toml",
    "go.mod",
    "CMakeLists.txt",
    "Makefile",
    "Justfile",
    "justfile",
    ".justfile",
    "makefile",
    "GNUmakefile",
    "vhdl_ls.toml",
}

local function normalize(path)
    path = vim.fs.normalize(vim.fn.fnamemodify(path, ":p")):gsub("/+$", "")
    if path == "" then
        return "/"
    end
    local parent, suffix = path, {}
    while parent do
        local real = vim.uv.fs_realpath(parent)
        if real then
            for i = #suffix, 1, -1 do
                real = vim.fs.joinpath(real, suffix[i])
            end
            return vim.fs.normalize(real)
        end
        suffix[#suffix + 1] = vim.fs.basename(parent)
        local next_parent = vim.fs.dirname(parent)
        if next_parent == parent then
            break
        end
        parent = next_parent
    end
    return path
end

local function contains(path, dir)
    return dir == "/" or path == dir or path:sub(1, #dir + 1) == dir .. "/"
end

function M.resolve(source)
    local buf = type(source) == "string" and vim.fn.bufnr(source) or (source or 0)
    if buf == 0 then
        buf = api.nvim_get_current_buf()
    end
    local valid = buf > 0 and api.nvim_buf_is_valid(buf)
    local raw = type(source) == "string" and source or (valid and api.nvim_buf_get_name(buf) or "")
    local cwd = normalize(vim.fn.getcwd())
    local path = raw ~= "" and not raw:match "^%w[%w+.-]*://" and normalize(raw) or nil
    local dir = path and (vim.fn.isdirectory(path) == 1 and path or vim.fs.dirname(path)) or cwd
    local candidates = {}
    local function candidate(root, reason)
        if type(root) == "string" and root ~= "" then
            root = normalize(root)
            if contains(path or dir, root) then
                candidates[#candidates + 1] = { root = root, reason = reason }
            end
        end
    end
    local override = valid and vim.b[buf].project_root or nil
    override = override or vim.t.project_root
    if type(override) == "string" and vim.fn.isdirectory(override) == 1 then
        return { root = normalize(override), reason = "override", candidates = {} }
    end
    local saved = valid and vim.b[buf].python_project_context
    if saved and saved.root then
        return { root = saved.root, reason = "terminal context", candidates = {} }
    end
    local terminal = valid and vim.b[buf].snacks_terminal
    if terminal and type(terminal.cwd) == "string" then
        return { root = normalize(terminal.cwd), reason = "terminal context", candidates = {} }
    end
    if valid then
        local ignored = vim.g.project_root_lsp_ignore or { "copilot" }
        for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
            if not vim.tbl_contains(ignored, client.name) then
                candidate(client.root_dir or (client.config or {}).root_dir, "LSP: " .. (client.name or "client"))
                for _, folder in ipairs(client.workspace_folders or (client.config or {}).workspace_folders or {}) do
                    candidate(
                        require("config.compat").uri.to_fname(folder.uri),
                        "workspace: " .. (client.name or "client")
                    )
                end
            end
        end
    end
    candidate(vim.fs.root(dir, { vim.g.project_root_markers or M.markers }), "project marker")
    local venv = require("features.python.environment").find(dir)
    if venv then
        candidate(vim.fs.dirname(venv), "Python environment")
    end
    table.sort(candidates, function(a, b)
        return #a.root == #b.root and a.reason < b.reason or #a.root > #b.root
    end)
    local fallback = dir
    while vim.fn.isdirectory(fallback) == 0 do
        local parent = vim.fs.dirname(fallback)
        if not parent or parent == fallback then
            break
        end
        fallback = parent
    end
    return {
        root = candidates[1] and candidates[1].root or fallback,
        reason = candidates[1] and candidates[1].reason or (path and "file directory" or "working directory"),
        candidates = candidates,
    }
end

function M.get(source)
    return M.resolve(source).root
end

function M.info()
    local result = M.resolve()
    local lines = { "Root: " .. result.root, "Reason: " .. result.reason, "Working directory: " .. vim.fn.getcwd() }
    for _, item in ipairs(result.candidates) do
        lines[#lines + 1] = "- " .. item.root .. " (" .. item.reason .. ")"
    end
    vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO, { title = "Project root" })
    return result
end

function M.setup()
    api.nvim_create_user_command("RootInfo", M.info, { desc = "Explain the current project root" })
    api.nvim_create_user_command("ProjectRoot", function(args)
        if args.bang then
            vim.t.project_root = nil
        elseif args.args ~= "" then
            local path = normalize(vim.fn.expand(args.args))
            if vim.fn.isdirectory(path) == 0 then
                return vim.notify("Project root must be an existing directory", vim.log.levels.ERROR)
            end
            vim.t.project_root = path
        else
            return M.info()
        end
        api.nvim_exec_autocmds("User", { pattern = "ProjectRootChanged" })
        M.info()
    end, { nargs = "?", complete = "dir", bang = true, desc = "Set this tab's project root; bang clears it" })
end

return M
