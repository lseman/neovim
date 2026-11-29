local M = {}

function M.setup()
    package.loaded["editor.actions"] = nil
    -- One owner removes obsolete bindings across all groups on reload.
    local map = require("editor.mappings").reset "config.keymaps"
    for _, group in ipairs({ "core", "navigation", "workspace" }) do
        local name = "config.keymaps." .. group
        package.loaded[name] = nil
        require(name).setup(map)
    end
end

return M
