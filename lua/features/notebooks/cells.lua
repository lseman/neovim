local M = {}

---List executable Quarto fences, excluding examples inside ordinary fences.
---@return {buf: integer, lnum: integer, end_lnum: integer, lang: string, preview: string}[]
function M.list(bufnr)
    bufnr = bufnr or vim.api.nvim_get_current_buf()
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    local cells = {}
    local fence, cell
    for row, line in ipairs(lines) do
        local indent, marker, info = line:match "^( *)([`~]+)(.*)$"
        local valid = marker and #indent <= 3 and #marker >= 3 and (marker:match "^`+$" or marker:match "^~+$")
        if fence then
            if valid and marker:sub(1, 1) == fence.char and #marker >= fence.length and info:match "^%s*$" then
                if cell then
                    cell.end_lnum = row
                end
                fence, cell = nil, nil
            elseif cell and cell.preview == "" and line:match "%S" then
                cell.preview = vim.trim(line)
            end
        elseif valid then
            fence = { char = marker:sub(1, 1), length = #marker }
            local lang = info:match "^%s*{%s*%.?([%w_+-]+)"
            if lang then
                cell = { buf = bufnr, lnum = row, end_lnum = #lines, lang = lang, preview = "" }
                cells[#cells + 1] = cell
            end
        end
    end
    return cells
end

function M.jump(lang, reverse)
    local row = vim.api.nvim_win_get_cursor(0)[1]
    local target
    for _, cell in ipairs(M.list()) do
        if not lang or cell.lang == lang then
            if reverse and cell.lnum < row then
                target = cell
            end
            if not reverse and cell.lnum > row then
                target = cell
                break
            end
        end
    end
    if target then
        vim.api.nvim_win_set_cursor(0, { target.lnum, 0 })
        return target
    end
    vim.notify(
        "No " .. (lang and (lang .. " ") or "") .. "executable cell " .. (reverse and "before" or "after") .. " cursor.",
        vim.log.levels.INFO
    )
end

function M.pick()
    local cells = M.list()
    if #cells == 0 then
        vim.notify("No executable cells found in this buffer.", vim.log.levels.INFO)
        return
    end
    local items = {}
    for index, cell in ipairs(cells) do
        items[index] = {
            idx = index,
            buf = cell.buf,
            pos = { cell.lnum, 0 },
            text = string.format("%d %s %s", cell.lnum, cell.lang, cell.preview),
            cell_lang = cell.lang,
            cell_preview = cell.preview,
        }
    end
    Snacks.picker.pick({
        title = "Notebook Cells",
        items = items,
        format = function(item)
            return {
                { "[" .. item.cell_lang .. "] ", "SnacksPickerLabel" },
                { "Ln " .. item.pos[1] .. "  ", "LineNr" },
                { item.cell_preview, "Normal" },
            }
        end,
        layout = { preset = "ivy", preview = "main" },
        main = { current = true },
    })
end

return M
