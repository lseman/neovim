local M = {}

function M.setup()
    -- One owner removes obsolete bindings across all groups on reload.
    local map = require("editor.mappings").reset "config.keymaps"
    for _, group in ipairs({ "core", "navigation", "workspace" }) do
        local name = "config.keymaps." .. group
        require(name).setup(map)
    end
end

return M
