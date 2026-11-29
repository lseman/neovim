local M = {}

local function cell(value)
    return tostring(value or ""):gsub("\n", " "):gsub("|", "\\|")
end

function M.write(path)
    local api = vim.api
    local buffer = api.nvim_get_current_buf()
    local lines = {
        "# Keymaps",
        "",
        "Generated from live Neovim mappings with `:KeymapsExport KEYMAPS.md`.",
        "",
        "This snapshot includes global mappings and the current buffer's mappings (filetype: `" .. cell(
            vim.bo[buffer].filetype ~= "" and vim.bo[buffer].filetype or "none"
        ) .. "`).",
        "Lazy plugin shortcuts appear before loading; filetype-specific mappings appear when their buffer is open.",
        "",
    }
    for _, mode in ipairs({ "n", "i", "x", "s", "o", "t", "c" }) do
        local rows = {}
        for _, source in ipairs({
            { maps = api.nvim_get_keymap(mode), scope = "global" },
            { maps = api.nvim_buf_get_keymap(buffer, mode), scope = "buffer" },
        }) do
            for _, map in ipairs(source.maps) do
                if map.desc and map.desc ~= "" and not map.lhs:match "^<Plug>" then
                    rows[#rows + 1] = { key = map.lhs, desc = map.desc, scope = source.scope }
                end
            end
        end
        table.sort(rows, function(a, b)
            return a.key == b.key and a.scope < b.scope or a.key < b.key
        end)
        if #rows > 0 then
            vim.list_extend(
                lines,
                { "## Mode `" .. mode .. "`", "", "| Key | Description | Scope |", "| --- | --- | --- |" }
            )
            for _, row in ipairs(rows) do
                -- HTML code handles keys containing literal backticks and pipes.
                local key = row.key
                    :gsub("&", "&amp;")
                    :gsub("<", "&lt;")
                    :gsub(">", "&gt;")
                    :gsub("|", "&#124;")
                    :gsub("^ ", "&lt;leader&gt;")
                lines[#lines + 1] = "| <code>" .. key .. "</code> | " .. cell(row.desc) .. " | " .. row.scope .. " |"
            end
            lines[#lines + 1] = ""
        end
    end
    vim.fn.writefile(lines, path)
    return lines
end

return M
