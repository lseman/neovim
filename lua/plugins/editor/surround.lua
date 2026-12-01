-- Keep Flash's s/S mappings; surround actions live under gs.
return {
    "nvim-mini/mini.surround",
    version = false,
    keys = {
        { "gsa", mode = { "n", "x" }, desc = "Add surrounding" },
        { "gsd", desc = "Delete surrounding" },
        { "gsr", desc = "Replace surrounding" },
        { "gsf", desc = "Find surrounding (right)" },
        { "gsF", desc = "Find surrounding (left)" },
        { "gsh", desc = "Highlight surrounding" },
    },
    opts = {
        mappings = {
            add = "gsa",
            delete = "gsd",
            replace = "gsr",
            find = "gsf",
            find_left = "gsF",
            highlight = "gsh",
        },
    },
}
