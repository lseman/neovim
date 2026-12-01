local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local calls = {}
for _, name in ipairs({ "from_vscode", "from_snipmate", "from_lua" }) do
    package.preload["luasnip.loaders." .. name] = function()
        return {
            lazy_load = function(opts)
                calls[#calls + 1] = { name = name, opts = opts }
            end,
        }
    end
end
local before = #api.nvim_get_autocmds({})
local snippets = require "features.snippets"
assert(#api.nvim_get_autocmds({}) == before, "importing snippets does not configure plugins")
snippets.setup()
assert(#calls == 3 and calls[3].name == "from_lua", "every loader initializes with default options")
assert(#api.nvim_get_autocmds({ group = "LuaSnipCleanup" }) == 1)
vim.g.lua_snippets_path = "/custom/snippets"
snippets.setup()
assert(calls[#calls].name == "from_lua" and calls[#calls].opts.paths == "/custom/snippets")
assert(#api.nvim_get_autocmds({ group = "LuaSnipCleanup" }) == 1, "repeat setup does not duplicate cleanup")
local buf = api.nvim_get_current_buf()
local unlinked = 0
package.loaded.luasnip = {
    session = { current_nodes = { [buf] = {} }, jump_active = false },
    unlink_current = function()
        unlinked = unlinked + 1
    end,
}
api.nvim_exec_autocmds("InsertLeave", { buffer = buf })
assert(unlinked == 1)
package.loaded.luasnip.session.jump_active = true
api.nvim_exec_autocmds("InsertLeave", { buffer = buf })
assert(unlinked == 1, "active snippet jumps retain their nodes")

local warnings = {}
vim.notify = function(message, level)
    assert(level == vim.log.levels.WARN)
    warnings[#warnings + 1] = message
end
package.loaded["luasnip.loaders.from_lua"].lazy_load = function(opts)
    if opts then
        error("broken custom snippets", 0)
    end
end
snippets.setup()
snippets.setup()
assert(#warnings == 1, "repeated loader failures are reported once")
assert(warnings[1]:find("from_lua", 1, true) and warnings[1]:find("/custom/snippets", 1, true))
assert(warnings[1]:find("broken custom snippets", 1, true), "include the underlying error")

-- A missing optional loader is quiet, but an explicitly requested one is not.
package.loaded["luasnip.loaders.from_snipmate"] = nil
package.preload["luasnip.loaders.from_snipmate"] = nil
snippets.setup()
assert(#warnings == 1, "missing unconfigured loaders remain optional")
vim.g.snipmate_snippets_path = "/requested/snippets"
snippets.setup()
assert(#warnings == 2 and warnings[2]:find("from_snipmate", 1, true))

-- A module's internal failure is not mistaken for an optional missing module.
package.preload["luasnip.loaders.from_snipmate"] = function()
    error("broken loader dependency", 0)
end
vim.g.snipmate_snippets_path = nil
snippets.setup()
assert(#warnings == 3 and warnings[3]:find("broken loader dependency", 1, true))
assert(#api.nvim_get_autocmds({ group = "LuaSnipCleanup" }) == 1)
print "PASS: snippet loaders, custom paths, cleanup, actionable errors, optional loaders, and warning deduplication"
