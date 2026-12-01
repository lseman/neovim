local M = {}
local reported = {}

local function report(name, stage, err)
    local message = "Snippet loader " .. name .. " (" .. stage .. "): " .. tostring(err)
    if not reported[message] then
        reported[message] = true
        vim.notify(message, vim.log.levels.WARN, { title = "Snippets" })
    end
end

function M.setup()
    local config = {
        vscode = {
            exclude = vim.g.vscode_snippets_exclude or {},
            paths = vim.g.vscode_snippets_path or "",
        },
        snipmate = {
            paths = vim.g.snipmate_snippets_path or "",
        },
        lua = {
            paths = vim.g.lua_snippets_path or "",
        },
    }

    local loaders = {
        { name = "from_vscode", config = config.vscode },
        { name = "from_snipmate", config = config.snipmate },
        { name = "from_lua", config = config.lua },
    }

    for _, entry in ipairs(loaders) do
        local module = "luasnip.loaders." .. entry.name
        local configured = entry.config.paths ~= "" or #(entry.config.exclude or {}) > 0
        local ok, loader = pcall(require, module)
        if not ok then
            local missing = tostring(loader):find("module '" .. module .. "' not found:", 1, true)
            if configured or not missing then
                report(entry.name, "require", loader)
            end
        else
            local loaded, err = pcall(loader.lazy_load)
            if not loaded then
                report(entry.name, "default paths", err)
            end
            if configured then
                loaded, err = pcall(loader.lazy_load, {
                    paths = entry.config.paths ~= "" and entry.config.paths or nil,
                    exclude = entry.config.exclude,
                })
                if not loaded then
                    report(entry.name, "configured paths: " .. vim.inspect(entry.config.paths), err)
                end
            end
        end
    end

    vim.api.nvim_create_autocmd("InsertLeave", {
        group = vim.api.nvim_create_augroup("LuaSnipCleanup", { clear = true }),
        desc = "Clean up LuaSnip snippet nodes when leaving insert mode",
        callback = function()
            local ok, ls = pcall(require, "luasnip")
            if not ok then
                return
            end
            local buf = vim.api.nvim_get_current_buf()
            if ls.session.current_nodes[buf] and not ls.session.jump_active then
                ls.unlink_current()
            end
        end,
    })
end

return M
