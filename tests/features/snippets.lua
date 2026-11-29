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
assert(require "config.luasnip" == snippets, "legacy require-for-setup entry point still configures snippets")
print "PASS: explicit snippet setup, all loader formats, custom paths, idempotence, and cleanup"
