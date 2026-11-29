local M = {}

function M.capabilities()
    -- Advertise the pinned Blink protocol contract before LSP initialization,
    -- without requiring Blink (which would trigger Lazy and load its UI).
    -- tests/plugins/completion.lua checks this against Blink's own capability helper.
    return vim.tbl_deep_extend("force", vim.lsp.protocol.make_client_capabilities(), {
        workspace = { fileOperations = { willRename = true, didRename = true } },
        textDocument = {
            completion = {
                completionItem = {
                    snippetSupport = true,
                    commitCharactersSupport = false,
                    documentationFormat = { "markdown", "plaintext" },
                    deprecatedSupport = true,
                    preselectSupport = false,
                    tagSupport = { valueSet = { 1 } },
                    insertReplaceSupport = true,
                    resolveSupport = {
                        properties = { "documentation", "detail", "additionalTextEdits", "command", "data" },
                    },
                    insertTextModeSupport = { valueSet = { 1 } },
                    labelDetailsSupport = true,
                },
                completionList = {
                    itemDefaults = { "commitCharacters", "editRange", "insertTextFormat", "insertTextMode", "data" },
                },
                contextSupport = true,
                insertTextMode = 1,
            },
        },
    })
end

return M
