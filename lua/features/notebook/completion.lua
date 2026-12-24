local M = {}
function M.new()
    return setmetatable({}, { __index = M })
end

function M:enabled()
    return vim.b.notebook_cell ~= nil and vim.bo.filetype == "python"
end

function M:get_completions(ctx, callback)
    local lsp = require "features.notebook.lsp"
    return lsp.request(ctx.bufnr, ctx.cursor, "textDocument/completion", function(result)
        if not result then
            callback(lsp.empty)
            return
        end
        local items = {}
        for _, item in ipairs(result.items or result) do
            -- Apply only the insertable text. Server edits refer to the analysis buffer.
            if not item.additionalTextEdits and not item.command and item.insertTextFormat ~= 2 then
                items[#items + 1] = {
                    label = item.label,
                    kind = item.kind,
                    detail = item.detail,
                    documentation = item.documentation,
                    insertText = item.textEdit and item.textEdit.newText or item.insertText or item.label,
                }
            end
        end
        callback({ items = items, is_incomplete_forward = true, is_incomplete_backward = true })
    end)
end
return M
