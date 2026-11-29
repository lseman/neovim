return {
    before_init = function(_, config)
        local context = require("features.python.context").resolve(
            vim.fs.joinpath(config.root_dir or vim.fn.getcwd(), "__lsp__.py")
        )
        config.settings =
            vim.tbl_deep_extend("force", config.settings or {}, { python = { pythonPath = context.executable } })
    end,
    settings = {
        basedpyright = {
            analysis = {
                typeCheckingMode = "standard",
                diagnosticSeverityOverrides = {
                    reportUnusedImport = "none",
                    reportUnusedVariable = "none",
                    reportUnusedExpression = "none",
                    reportDuplicateImport = "none",
                    reportMissingImports = "warning",
                },
                autoImportCompletions = true,
                useLibraryCodeForTypes = true,
            },
        },
    },
}
