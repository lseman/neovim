return {
    "L3MON4D3/LuaSnip",
    event = "InsertEnter",
    build = "make install_jsregexp",
    dependencies = { "rafamadriz/friendly-snippets", "honza/vim-snippets" },
    opts = {
        history = true,
        updateevents = "TextChanged,TextChangedI",
        delete_check_events = "TextChanged,InsertLeave",
        enable_autosnippets = true,
        region_check_events = "CursorMoved",
    },
    config = function(_, opts)
        local ls = require "luasnip"
        ls.setup(opts)
        require("features.snippets").setup()

        vim.keymap.set({ "i", "s" }, "<C-k>", function()
            if ls.expand_or_jumpable() then
                ls.expand_or_jump()
            end
        end, {
            silent = true,
            desc = "Expand or jump snippet",
        })

        vim.keymap.set({ "i", "s" }, "<C-j>", function()
            if ls.jumpable(-1) then
                ls.jump(-1)
            end
        end, {
            silent = true,
            desc = "Jump back in snippet",
        })
    end,
}
