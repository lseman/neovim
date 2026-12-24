return {
    before_init = function(params, config)
        local source = vim.fs.joinpath(config.root_dir or vim.fn.getcwd(), "__lsp__.py")
        if require("editor.tools").executable(require("editor.tools.catalog").servers.ty, source) then
            -- ty owns undefined names in the editor. CLI and formatters retain project settings.
            params.initializationOptions = vim.tbl_deep_extend("force", params.initializationOptions or {}, {
                settings = { lint = { ignore = { "F821", "F823" } } },
            })
        end
    end,
    on_attach = function(client)
        client.server_capabilities.hoverProvider = false
    end,
}
