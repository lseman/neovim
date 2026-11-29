-- plugins/jupytext.lua  (or wherever you keep notebook-related plugins)
return {
    "GCBallesteros/jupytext.nvim",
    version = "*",
    lazy = false, -- MUST be false: registers BufReadCmd for *.ipynb at startup

    opts = {
        -- Command to call (usually 'jupytext' if in PATH)
        jupytext = "jupytext",

        -- Local notebook output format for Jupytext.
        -- Use Quarto markdown so notebook markdown and LaTeX render more easily.
        output_extension = "qmd",
        style = "quarto",

        -- Automatically sync .ipynb ↔ text file on save/read
        autosync = true,
        custom_language_formatting = {
            python = {
                extension = "qmd",
                style = "quarto",
                force_ft = "quarto",
            },
        },
        -- File patterns to sync (add more if needed)
        sync_patterns = {
            "*.ipynb", -- always include the notebook itself
            "*.py",
            "*.md",
            "*.qmd",
            "*.jl",
            "*.R",
            "*.Rmd",
        },

        -- Enable handling of jupytext://... URL schemes (optional)
        handle_url_schemes = true,
    },

    config = function(_, opts)
        require("jupytext").setup(opts)

        require("features.notebooks.jupytext").setup()
    end,
}
