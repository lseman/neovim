return {
    before_init = function(_, config)
        local source = vim.fs.joinpath(config.root_dir or vim.fn.getcwd(), "__lsp__.py")
        config.settings = vim.tbl_deep_extend("force", config.settings or {}, {
            ty = require("features.python.ty").settings(source),
        })
    end,
}
