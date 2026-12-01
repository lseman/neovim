-- Extract inert HTML tables from MIME bundles; no browser, kernel, or DOM needed.
local M = {}
local document = require "notebook.document"
local cache = setmetatable({}, { __mode = "k" })
local entities = {
    amp = "&",
    lt = "<",
    gt = ">",
    quot = '"',
    apos = "'",
    nbsp = " ",
    ensp = " ",
    emsp = " ",
    thinsp = " ",
    ndash = "–",
    mdash = "—",
    hellip = "…",
    times = "×",
    divide = "÷",
    plusmn = "±",
    deg = "°",
    euro = "€",
    pound = "£",
    copy = "©",
    reg = "®",
    trade = "™",
}
local function decode(text)
    return (
        text:gsub("&(#?[%w]+);", function(entity)
            if entities[entity] then
                return entities[entity]
            end
            local n = entity:match "^#(%d+)$"
            local hex = entity:match "^#[xX](%x+)$"
            n = hex and tonumber(hex, 16) or tonumber(n)
            if n and n > 0 and n < 0x110000 and not (n >= 0xd800 and n <= 0xdfff) then
                return vim.fn.nr2char(n)
            end
            return "&" .. entity .. ";"
        end)
    )
end

local function text(parts)
    return vim.trim(decode(table.concat(parts)):gsub("\194\160", " "):gsub("[%z\1-\31\127]", " "):gsub("%s+", " "))
end

local function span(attributes, name)
    local value = attributes:match("%s" .. name .. "%s*=%s*['\"]?%s*(%d+)")
    return math.max(1, tonumber(value) or 1)
end

local function model(rows)
    local grid, headings, width, occupied = {}, {}, 0, 0
    for r, row in ipairs(rows) do
        grid[r] = grid[r] or {}
        local col = 1
        for _, cell in ipairs(row.cells) do
            while grid[r][col] ~= nil do
                col = col + 1
            end
            -- Reject pathological spans rather than allocating an enormous grid.
            if cell.colspan > 200000 then
                return nil
            end
            for y = r, math.min(#rows, r + cell.rowspan - 1) do
                grid[y] = grid[y] or {}
                for x = col, col + cell.colspan - 1 do
                    occupied = occupied + 1
                    if occupied > 200000 then
                        return nil
                    end
                    if grid[y][x] ~= nil then
                        return nil
                    end
                    grid[y][x] = cell.value
                end
            end
            col = col + cell.colspan
            width = math.max(width, col - 1)
        end
        headings[r] = row.heading
    end
    if width == 0 then
        return nil
    end
    local headers, data = {}, {}
    for col = 1, width do
        headers[col] = ""
    end
    local header = true
    for r, row in ipairs(grid) do
        for col = 1, width do
            row[col] = row[col] or ""
        end
        if header and headings[r] then
            for col = 1, width do
                local label = row[col]
                if label ~= "" and label ~= headers[col] then
                    headers[col] = headers[col] == "" and label or headers[col] .. " / " .. label
                end
            end
        else
            header = false
            data[#data + 1] = row
        end
    end
    for col = 1, width do
        if headers[col] == "" then
            headers[col] = ("Column %d"):format(col)
        end
    end
    return { headers = headers, rows = data }
end

-- A small tokenizer handles quoted '>' characters, comments, and inert scripts/styles.
function M.parse(html)
    local result, current, row, cell = {}, nil, nil, nil
    local offset, depth, ignored, in_head = 1, 0, nil, false
    local function finish_cell()
        if cell and row then
            cell.value = text(cell.parts)
            cell.parts = nil
            row.cells[#row.cells + 1] = cell
        end
        cell = nil
    end
    local function finish_row()
        finish_cell()
        if row and current and #row.cells > 0 then
            if not row.heading then
                row.heading = true
                for _, entry in ipairs(row.cells) do
                    if not entry.header then
                        row.heading = false
                        break
                    end
                end
            end
            current[#current + 1] = row
        end
        row = nil
    end
    while offset <= #html do
        local first = html:find("<", offset, true)
        if not first then
            if cell and not ignored then
                cell.parts[#cell.parts + 1] = html:sub(offset)
            end
            break
        end
        if cell and not ignored then
            cell.parts[#cell.parts + 1] = html:sub(offset, first - 1)
        end
        if html:sub(first, first + 3) == "<!--" then
            local last = html:find("-->", first + 4, true)
            if not last then
                break
            end
            offset = last + 3
        else
            local last, quote = first + 1, nil
            while last <= #html do
                local char = html:sub(last, last)
                if quote then
                    if char == quote then
                        quote = nil
                    end
                elseif char == '"' or char == "'" then
                    quote = char
                elseif char == ">" then
                    break
                end
                last = last + 1
            end
            if last > #html then
                break
            end
            local tag = html:sub(first + 1, last - 1)
            local closing, name, attributes = tag:match "^%s*(/?)%s*([%w]+)(.*)$"
            name = name and name:lower()
            if ignored then
                if closing == "/" and name == ignored then
                    ignored = nil
                end
            elseif name == "script" or name == "style" then
                if closing ~= "/" then
                    ignored = name
                end
            elseif name == "table" then
                if closing ~= "/" then
                    depth = depth + 1
                    if depth == 1 then
                        current, row, cell, in_head = {}, nil, nil, false
                    end
                else
                    if depth == 1 and current then
                        finish_row()
                        local parsed = model(current)
                        if parsed then
                            result[#result + 1] = parsed
                        end
                        current = nil
                    end
                    depth = math.max(0, depth - 1)
                end
            elseif depth == 1 and current then
                if name == "thead" then
                    in_head = closing ~= "/"
                elseif name == "tr" then
                    finish_row()
                    if closing ~= "/" then
                        row = { cells = {}, heading = in_head }
                    end
                elseif name == "td" or name == "th" then
                    finish_cell()
                    if closing ~= "/" and row then
                        local attrs = attributes:lower()
                        cell = {
                            parts = {},
                            header = name == "th",
                            colspan = span(attrs, "colspan"),
                            rowspan = span(attrs, "rowspan"),
                        }
                    end
                elseif cell and (name == "br" or name == "p" or name == "div") then
                    cell.parts[#cell.parts + 1] = " "
                end
            end
            offset = last + 1
        end
    end
    return result
end

function M.from_bundle(bundle)
    if type(bundle) ~= "table" or not bundle["text/html"] then
        return {}
    end
    local raw = bundle["text/html"]
    local saved = cache[bundle]
    if not saved or saved.raw ~= raw then
        local ok, html = pcall(document.text, raw)
        saved = { raw = raw, tables = ok and M.parse(html) or {} }
        cache[bundle] = saved
    end
    return saved.tables
end

function M.from_cell(cell)
    local found = {}
    for index, output in ipairs(cell.outputs or {}) do
        for number, data in ipairs(M.from_bundle(output.data)) do
            found[#found + 1] = { output = index, number = number, data = data }
        end
    end
    return found
end

local function shorten(value, limit)
    if not limit or vim.fn.strdisplaywidth(value) <= limit then
        return value, false
    end
    local result = ""
    for char in value:gmatch "[%z\1-\127\194-\244][\128-\191]*" do
        if vim.fn.strdisplaywidth(result .. char .. "…") > limit then
            break
        end
        result = result .. char
    end
    return result .. "…", true
end

-- Markdown previews are bounded; plain inspection keeps all saved values and columns.
function M.format(data, opts)
    opts = opts or {}
    local columns = math.min(#data.headers, opts.columns or #data.headers)
    local rows = math.min(#data.rows, opts.rows or #data.rows)
    local values, widths, shortened = {}, {}, false
    for r = 0, rows do
        local original = r == 0 and data.headers or data.rows[r]
        local line = {}
        for col = 1, columns do
            local value, changed = shorten(original[col] or "", opts.cell_width)
            shortened = shortened or changed
            if opts.markdown then
                value = value
                    :gsub("\\", "\\\\")
                    :gsub("([|`*_%[%]])", "\\%1")
                    :gsub("&", "&amp;")
                    :gsub("<", "&lt;")
                    :gsub(">", "&gt;")
            end
            line[col] = value
            widths[col] = math.max(widths[col] or 3, vim.fn.strdisplaywidth(value))
        end
        values[#values + 1] = line
    end
    local lines = {}
    local function line(parts)
        local padded = {}
        for col, value in ipairs(parts) do
            padded[col] = value .. string.rep(" ", widths[col] - vim.fn.strdisplaywidth(value))
        end
        return opts.markdown and ("| " .. table.concat(padded, " | ") .. " |") or table.concat(padded, "  ")
    end
    for r, parts in ipairs(values) do
        lines[#lines + 1] = line(parts)
        if r == 1 then
            local divider = {}
            for col = 1, columns do
                divider[col] = string.rep("-", widths[col])
            end
            lines[#lines + 1] = line(divider)
        end
    end
    if opts.markdown and (rows < #data.rows or columns < #data.headers or shortened) then
        lines[#lines + 1] = ""
        lines[#lines + 1] = ("Showing %d/%d rows · %d/%d columns%s · :NotebookTable for full saved table"):format(
            rows,
            #data.rows,
            columns,
            #data.headers,
            shortened and " · values shortened" or ""
        )
    end
    return lines
end

return M
