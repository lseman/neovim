local M = {}
local editor_modules = {
    "config.options",
    "config.autocmds",
    "config.diagnostics",
    "config.highlight",
    "editor.buffer",
    "editor.lsp",
    "editor.editing",
    "editor.folding",
    "editor.tab_buffers",
    "editor.root",
    "editor.sessions",
    "editor.tools",
    "editor.tasks",
    "editor.statusline",
    "features.cheatsheet",
    "config.keymaps",
    "config.python",
    "config.commands",
}

local function load(name, reload)
    if reload and name:match "^config%." then
        package.loaded[name] = nil
    end
    local module = require(name)
    if type(module) == "table" and type(module.setup) == "function" then
        if name == "config.options" then
            module.setup(reload)
        else
            module.setup()
        end
    end
end

function M.setup(reload)
    local errors = {}
    if reload then
        local ok, err = pcall(function()
            require("config.ui").reload()
        end)
        if not ok then
            errors[#errors + 1] = "config.ui: " .. tostring(err)
        end
    end
    for _, name in ipairs(editor_modules) do
        -- Options precede plugin initialization; runtime callbacks follow it.
        local ok, err = pcall(load, name, reload)
        if not ok then
            errors[#errors + 1] = name .. ": " .. tostring(err)
        end
        if name == "config.options" and not reload then
            local lazy_ok, lazy_err = pcall(load, "config.lazy", false)
            if not lazy_ok then
                errors[#errors + 1] = "config.lazy: " .. tostring(lazy_err)
            end
        end
    end
    if #errors > 0 then
        vim.notify(table.concat(errors, "\n"), vim.log.levels.ERROR)
    end
    return #errors == 0
end

return M
