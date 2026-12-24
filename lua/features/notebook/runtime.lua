local M = {}
local api = vim.api

function M.request(buf, cursor, op, callback)
    local state = require("notebook").state(buf)
    if not state or not state.editor_cells[buf] then
        callback(nil)
        return
    end
    local line = api.nvim_buf_get_lines(buf, cursor[1] - 1, cursor[1], false)[1]
    local code = op == "complete" and line:sub(1, cursor[2]) or line
    local tick = api.nvim_buf_get_changedtick(buf)
    return require("notebook.intelligence").request(
        state,
        op,
        code,
        vim.str_utfindex(code, "utf-32", cursor[2], false),
        function(content)
            if
                not api.nvim_buf_is_valid(buf)
                or api.nvim_buf_get_changedtick(buf) ~= tick
                or require("notebook").state(buf) ~= state
            then
                content = nil
            end
            callback(content, code, cursor[1])
        end
    )
end

function M.hover()
    local buf, win = api.nvim_get_current_buf(), api.nvim_get_current_win()
    local cursor = api.nvim_win_get_cursor(win)
    local function current()
        return api.nvim_get_current_win() == win
            and api.nvim_get_current_buf() == buf
            and vim.deep_equal(api.nvim_win_get_cursor(win), cursor)
    end
    local function show(lines, ft)
        vim.lsp.util.open_floating_preview(lines, ft, { border = "rounded", focus_id = "notebook-hover" })
    end
    M.request(buf, cursor, "inspect", function(result)
        if not current() then
            return
        end
        local data = result and result.found and result.data
        if data and type(data["text/plain"]) == "string" then
            local plain = data["text/plain"]:gsub("\27%[[%d;]*m", "")
            return show(vim.split(plain, "\n", { plain = true }), "text")
        end
        require("features.notebook.lsp").request(buf, cursor, "textDocument/hover", function(static)
            if not current() then
                return
            end
            if static and static.contents then
                local lines = vim.lsp.util.convert_input_to_markdown_lines(static.contents)
                if #lines > 0 then
                    return show(lines, "markdown")
                end
            end
            vim.notify "No notebook documentation found"
        end)
    end)
end

return M
