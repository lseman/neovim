local M = {}
local events = { "config.autocmds", "config.diagnostics", "config.highlight" }
local editor = {
    "editor.buffers",
    "editor.lsp",
    "editor.editing",
    "editor.folding",
    "editor.buffers.tabs",
    "editor.root",
    "editor.sessions",
    "editor.tools",
    "editor.tasks",
    "editor.statusline",
}
local features = { "features.cheatsheet", "config.python" }
local bindings = { "config.keymaps", "config.commands" }

function M.setup(reload)
    local errors = {}
    local function attempt(name, fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then
            errors[#errors + 1] = name .. ": " .. tostring(err)
        end
    end

    local function setup(name, ...)
        if reload and name:match "^config%." then
            package.loaded[name] = nil
        end
        require(name).setup(...)
    end

    if reload then
        attempt("config.ui", function()
            require("config.ui").reload()
        end)
        for name in pairs(package.loaded) do
            if type(name) == "string" and (name == "editor.actions" or name:match "^config%.keymaps%.") then
                package.loaded[name] = nil
            end
        end
    end

    -- Plugins read preferences during initialization and own their own lifecycle.
    attempt("config.options", setup, "config.options", reload)
    if not reload then
        attempt("config.lazy", require, "config.lazy")
    end
    for _, phase in ipairs({ events, editor, features, bindings }) do
        for _, name in ipairs(phase) do
            attempt(name, setup, name)
        end
    end
    if #errors > 0 then
        vim.notify(table.concat(errors, "\n"), vim.log.levels.ERROR)
    end
    return #errors == 0
end

return M
