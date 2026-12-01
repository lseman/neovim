return {
    "MagicDuck/grug-far.nvim",
    cmd = { "GrugFar", "GrugFarWithin" },
    keys = {
        {
            "<leader>rr",
            function()
                require("grug-far").open()
            end,
            desc = "Search and replace",
        },
        {
            "<leader>rw",
            function()
                require("grug-far").open({
                    prefills = {
                        search = vim.fn.expand "<cword>",
                    },
                })
            end,
            desc = "Replace word",
        },
        {
            "<leader>rs",
            function()
                require("grug-far").open({
                    transient = true,
                })
            end,
            desc = "Search and replace scratch",
        },
        {
            "<leader>rR",
            function()
                require("grug-far").with_visual_selection()
            end,
            mode = "v",
            desc = "Search and replace selection",
        },
    },
    opts = {
        startInInsertMode = false,
        transient = false,
        maxSearchCharsInTitles = 40,
        engines = {
            ripgrep = {
                path = "rg",
            },
        },
        windowCreationCommand = "botright split",
    },
}
