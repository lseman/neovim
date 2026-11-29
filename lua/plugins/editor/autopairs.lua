return {
    "windwp/nvim-autopairs",
    event = "InsertEnter",
    opts = {
        fast_wrap = {
            map = "<M-e>",
            chars = { "{", "[", "(", '"', "'" },
            pattern = [=[[%'%"%)%>%]%)%}%,] ]=],
            end_key = "$",
            keys = "qwertyuiopzxcvbnmasdfghjkl",
            check_comma = true,
            highlight = "PmenuSel",
            highlight_grey = "LineNr",
        },
        disable_filetype = { "vim", "spectre_panel", "dap-repl" },
        enable_moveright = true,
        enable_afterquote = true,
        enable_check_bracket_line = true,
        enable_bracket_in_quote = true,
        break_undo = true,
        map_cr = true,
        map_bs = true,
        disable_in_macro = true,
    },
    config = function(_, opts)
        local npairs = require "nvim-autopairs"
        local Rule = require "nvim-autopairs.rule"
        local cond = require "nvim-autopairs.conds"
        npairs.setup(opts)
        npairs.add_rules({
            Rule("f'", "'", "python"):with_pair(cond.before_regex "%a+"),
            Rule('f"', '"', "python"):with_pair(cond.before_regex "%a+"),
            Rule("```", "```", "markdown"):with_cr(cond.none()),
            Rule("$", "$", "tex"):with_pair(cond.not_after_regex "%%"),
        })
    end,
}
