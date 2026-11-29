local M = {}
local git_ns = vim.api.nvim_create_namespace "OilGitStatus"
local git_cache = {}
local generations = {}

local function setup_oil_git_highlights()
    local ui = require "config.ui"
    vim.api.nvim_set_hl(0, "OilGitAdded", {
        fg = ui.color "success",
        bold = true,
    })

    vim.api.nvim_set_hl(0, "OilGitModified", {
        fg = ui.color "warning",
        bold = true,
    })

    vim.api.nvim_set_hl(0, "OilGitDeleted", {
        fg = ui.color "error",
        bold = true,
    })

    vim.api.nvim_set_hl(0, "OilGitUntracked", {
        fg = ui.color "info",
        bold = true,
    })

    vim.api.nvim_set_hl(0, "OilGitIgnored", {
        fg = ui.color "muted",
    })

    vim.api.nvim_set_hl(0, "OilGitRenamed", {
        fg = ui.color "purple",
        bold = true,
    })

    vim.api.nvim_set_hl(0, "OilGitConflict", {
        fg = ui.color "error",
        bold = true,
    })
end

local function git_status_style(xy)
    -- Merge conflicts: highest priority
    if xy:find("U", 1, true) or xy == "AA" or xy == "DD" then
        return "U", "OilGitConflict", 100
    end

    -- Ignored
    if xy == "!!" then
        return "!", "OilGitIgnored", 10
    end

    -- Untracked
    if xy == "??" then
        return "?", "OilGitUntracked", 30
    end

    local x = xy:sub(1, 1)
    local y = xy:sub(2, 2)

    -- Deleted
    if x == "D" or y == "D" then
        return "D", "OilGitDeleted", 90
    end

    -- Renamed
    if x == "R" then
        return "R", "OilGitRenamed", 80
    end

    -- Added
    if x == "A" then
        return "A", "OilGitAdded", 70
    end

    -- Modified / type changed
    if x == "M" or y == "M" or x == "T" or y == "T" then
        return "M", "OilGitModified", 60
    end

    return "•", "OilGitModified", 20
end

function M.refresh(bufnr)
    local oil = require "oil"
    local dir = oil.get_current_dir(bufnr)
    if not dir then
        return
    end

    local cache_key = dir
    local token = {}
    generations[bufnr] = token
    local function paint(statuses)
        if generations[bufnr] ~= token or not vim.api.nvim_buf_is_valid(bufnr) or oil.get_current_dir(bufnr) ~= dir then
            return
        end
        vim.api.nvim_buf_clear_namespace(bufnr, git_ns, 0, -1)
        local line_count = vim.api.nvim_buf_line_count(bufnr)
        for lnum = 0, line_count - 1 do
            local entry = oil.get_entry_on_line(bufnr, lnum + 1)
            if entry then
                local name = entry.name
                if entry.type == "directory" then
                    name = name .. "/"
                end
                local status = statuses[name]
                if status then
                    vim.api.nvim_buf_set_extmark(bufnr, git_ns, lnum, 0, {
                        sign_text = status[1],
                        sign_hl_group = status[2],
                        priority = 1,
                    })
                end
            end
        end
    end

    if git_cache[cache_key] then
        paint(git_cache[cache_key])
    end

    vim.system({ "git", "-C", dir, "rev-parse", "--show-toplevel" }, {
        text = true,
    }, function(root_res)
        if generations[bufnr] ~= token then
            return
        end
        if root_res.code ~= 0 then
            git_cache[cache_key] = {}
            vim.schedule(function()
                paint({})
            end)
            return
        end
        local root = root_res.stdout:gsub("\n$", "")
        local dir_norm = vim.fs.normalize(dir):gsub("/+$", "")
        local prefix = dir_norm == root and "" or (dir_norm:sub(#root + 2) .. "/")

        vim.system(
            { "git", "-C", root, "status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignored" },
            {},
            function(res)
                local statuses = {}
                if res.code == 0 and res.stdout then
                    local records = vim.split(res.stdout, "\0", { plain = true, trimempty = true })
                    local index = 1
                    while index <= #records do
                        local record = records[index]
                        local xy, name = record:sub(1, 2), record:sub(4)
                        -- With -z, rename destination comes first, followed by the old path.
                        if xy:find "[RC]" then
                            index = index + 1
                        end
                        if prefix == "" or vim.startswith(name, prefix) then
                            local rel = name:sub(#prefix + 1)
                            local direct, nested = rel:match "^([^/]+)(/?.*)$"
                            if direct then
                                local sign, hl, priority = git_status_style(xy)
                                local key = nested ~= "" and (direct .. "/") or direct
                                if not statuses[key] or priority > statuses[key][3] then
                                    statuses[key] = { sign, hl, priority }
                                end
                            end
                        end
                        index = index + 1
                    end
                end
                vim.schedule(function()
                    if generations[bufnr] ~= token then
                        return
                    end
                    git_cache[cache_key] = statuses
                    paint(statuses)
                end)
            end
        )
    end)
end

function M.setup()
    setup_oil_git_highlights()
    local group = vim.api.nvim_create_augroup("OilGitStatus", { clear = true })
    vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = setup_oil_git_highlights })
    vim.api.nvim_create_autocmd("BufWipeout", {
        group = group,
        callback = function(args)
            generations[args.buf] = nil
        end,
    })
    vim.api.nvim_create_autocmd("User", {
        pattern = "OilEnter",
        group = group,
        callback = function(args)
            M.refresh(args.data.buf)
        end,
    })
end

return M
