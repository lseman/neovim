return {
    "saghen/blink.cmp",
    event = { "InsertEnter", "CmdlineEnter" },
    build = function()
        require("blink.cmp").build():pwait()
    end,

    dependencies = { "saghen/blink.lib", "L3MON4D3/LuaSnip" },
    ---@module 'blink.cmp'
    ---@type blink.cmp.Config
    opts = function()
        return require "config.completion"()
    end,
    opts_extend = { "sources.default" },
}
