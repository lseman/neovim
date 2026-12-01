-- Incremental terminal text projection; original stream bytes stay in notebook JSON.
local M = {}
local streams = setmetatable({}, { __mode = "k" })
local colors = {
    "#000000",
    "#cd3131",
    "#0dbc79",
    "#e5e510",
    "#2472c8",
    "#bc3fbc",
    "#11a8cd",
    "#e5e5e5",
    "#666666",
    "#f14c4c",
    "#23d18b",
    "#f5f543",
    "#3b8eea",
    "#d670d6",
    "#29b8db",
    "#ffffff",
}

local function color(n)
    if n < 16 then
        return colors[n + 1]
    end
    if n >= 232 then
        local v = 8 + (n - 232) * 10
        return ("#%02x%02x%02x"):format(v, v, v)
    end
    n = n - 16
    local function channel(v)
        return v == 0 and 0 or 55 + v * 40
    end
    return ("#%02x%02x%02x"):format(channel(math.floor(n / 36)), channel(math.floor(n / 6) % 6), channel(n % 6))
end

local function sgr(state, parameters)
    local values = vim.split(parameters == "" and "0" or parameters, ";", { plain = true })
    local i = 1
    local style = vim.tbl_extend("force", {}, state.style)
    while i <= #values do
        local n = tonumber(values[i]) or 0
        if n == 0 then
            style = {}
        elseif n == 1 then
            style.bold = true
        elseif n == 3 then
            style.italic = true
        elseif n == 4 then
            style.underline = true
        elseif n == 22 then
            style.bold = nil
        elseif n == 23 then
            style.italic = nil
        elseif n == 24 then
            style.underline = nil
        elseif n == 39 then
            style.fg = nil
        elseif n == 49 then
            style.bg = nil
        elseif n >= 30 and n <= 37 then
            style.fg = color(n - 30)
        elseif n >= 90 and n <= 97 then
            style.fg = color(n - 90 + 8)
        elseif n >= 40 and n <= 47 then
            style.bg = color(n - 40)
        elseif n >= 100 and n <= 107 then
            style.bg = color(n - 100 + 8)
        elseif n == 38 or n == 48 then
            local key = n == 38 and "fg" or "bg"
            if values[i + 1] == "5" and tonumber(values[i + 2]) then
                local value = tonumber(values[i + 2])
                if value >= 0 and value <= 255 then
                    style[key] = color(value)
                end
                i = i + 2
            elseif values[i + 1] == "2" then
                local r, g, b = tonumber(values[i + 2]), tonumber(values[i + 3]), tonumber(values[i + 4])
                if r and g and b and math.min(r, g, b) >= 0 and math.max(r, g, b) <= 255 then
                    style[key] = ("#%02x%02x%02x"):format(r, g, b)
                end
                i = i + 4
            end
        end
        i = i + 1
    end
    state.style = style
end

local function consume(state, chunk)
    local text = state.pending .. chunk
    state.pending = ""
    local i = 1
    while i <= #text do
        local byte = text:byte(i)
        local row = state.rows[state.row]
        if byte == 27 then
            local rest = text:sub(i)
            if #rest == 1 then
                state.pending = rest
                break
            end
            if rest:sub(2, 2) == "[" then
                local sequence, parameters, op = rest:match "^(\27%[([%d;?]*)([ -/]*[@-~]))"
                if not sequence then
                    if rest:match "^\27%[[%d;?]*[ -/]*$" and #rest < 1024 then
                        state.pending = rest
                        break
                    end
                    i = i + 1
                else
                    if op == "m" then
                        sgr(state, parameters)
                    elseif op == "K" and row then
                        local mode = tonumber(parameters) or 0
                        if mode == 0 then
                            for col = #row, state.col, -1 do
                                row[col] = nil
                            end
                        elseif mode == 2 then
                            state.rows[state.row] = {}
                        elseif mode == 1 then
                            for col = 1, math.min(state.col, #row) do
                                row[col] = { " ", {} }
                            end
                        end
                    elseif op == "G" then
                        state.col = math.max(1, math.min(100000, tonumber(parameters) or 1))
                    elseif op == "C" then
                        state.col = math.min(100000, state.col + (tonumber(parameters) or 1))
                    elseif op == "D" then
                        state.col = math.max(1, state.col - (tonumber(parameters) or 1))
                    end
                    i = i + #sequence
                end
            elseif rest:sub(2, 2) == "]" then
                local finish = rest:find("\7", 3, true)
                local st = rest:find("\27\\", 3, true)
                if st and (not finish or st < finish) then
                    finish = st + 1
                end
                if not finish then
                    if #rest < 8192 then
                        state.pending = rest
                        break
                    end
                    i = #text + 1
                else
                    i = i + finish
                end
            else
                i = i + 2
            end
        elseif byte == 13 then
            state.col = 1
            i = i + 1
        elseif byte == 10 then
            state.row = state.row + 1
            if state.row <= state.limit then
                state.rows[state.row] = {}
            end
            state.col = 1
            i = i + 1
        elseif byte == 8 then
            state.col = math.max(1, state.col - 1)
            i = i + 1
        elseif byte == 9 then
            local count = 8 - ((state.col - 1) % 8)
            for _ = 1, count do
                if row then
                    row[state.col] = { " ", state.style }
                end
                state.col = state.col + 1
            end
            i = i + 1
        elseif byte < 32 or byte == 127 then
            i = i + 1
        else
            local size = byte < 128 and 1 or byte < 224 and 2 or byte < 240 and 3 or 4
            if row then
                for col = #row + 1, state.col - 1 do
                    row[col] = { " ", {} }
                end
                row[state.col] = { text:sub(i, i + size - 1), state.style }
            end
            state.col = state.col + 1
            i = i + size
        end
    end
end

local function state_for(output, limit)
    limit = limit or 200
    local state = streams[output]
    if not state or state.raw ~= output.text or state.limit < limit then
        state = { rows = { {} }, row = 1, limit = limit, col = 1, style = {}, pending = "", raw = output.text }
        consume(state, require("notebook.document").text(output.text))
        streams[output] = state
    end
    return state
end

function M.append(output, text)
    local state = state_for(output)
    output.text = require("notebook.document").text(output.text) .. text
    consume(state, text)
    state.raw = output.text
end

function M.view(output, limit)
    limit = limit or 200
    local state = state_for(output, limit)
    local lines, highlights = {}, {}
    for row = 1, math.min(state.row, limit) do
        local parts, offset = {}, 0
        local active
        for _, cell in ipairs(state.rows[row]) do
            parts[#parts + 1] = cell[1]
            local style = cell[2]
            if not active or active.style ~= style then
                active = { row = row, col = offset, finish = offset, style = style }
                if next(style) then
                    highlights[#highlights + 1] = active
                end
            end
            offset = offset + #cell[1]
            active.finish = offset
        end
        lines[#lines + 1] = table.concat(parts)
    end
    return lines, highlights, state.row
end

return M
