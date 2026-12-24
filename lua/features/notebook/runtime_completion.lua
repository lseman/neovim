local M = {}
function M.new()
    return setmetatable({}, { __index = M })
end

function M:enabled()
    return vim.b.notebook_cell ~= nil and vim.bo.filetype == "python"
end

function M:get_completions(ctx, callback)
    local runtime = require "features.notebook.runtime"
    return runtime.request(ctx.bufnr, ctx.cursor, "complete", function(result, prefix, row)
        local items = {}
        if result and type(result.matches) == "table" then
            local start, finish = result.cursor_start, result.cursor_end
            local length = vim.str_utfindex(prefix, "utf-32")
            if
                type(start) == "number"
                and type(finish) == "number"
                and start >= 0
                and start <= finish
                and finish <= length
            then
                local first = vim.str_byteindex(prefix, "utf-32", start)
                local last = vim.str_byteindex(prefix, "utf-32", finish)
                for _, match in ipairs(result.matches) do
                    if type(match) == "string" then
                        items[#items + 1] = {
                            label = match,
                            textEdit = {
                                newText = match,
                                range = {
                                    start = { line = row - 1, character = first },
                                    ["end"] = { line = row - 1, character = last },
                                },
                            },
                        }
                    end
                end
            end
        end
        callback({ items = items, is_incomplete_forward = true, is_incomplete_backward = true })
    end)
end
return M
