-- Logical Markdown sections span notebook cells. Fold evaluation is an O(1) lookup.
local M = {}
local api = vim.api
local cells = require "notebook.cells"
local document = require "notebook.document"
local sources = setmetatable({}, { __mode = "k" })
local buffers = {}
local last_defaults
local expression = "v:lua.require'notebook.outline'.foldexpr(v:lnum)"

local function source(cell)
    local saved = sources[cell]
    if saved and saved.source == cell.source and saved.kind == cell.cell_type then
        return saved
    end
    local text = document.text(cell.source)
    local headings, fence, previous = {}, nil, nil
    local math_rows = {}
    local split = vim.split(text, "\n", { plain = true })
    if cell.cell_type == "markdown" then
        for _, equation in ipairs(require("notebook.math").find(split)) do
            for line = equation.row, equation.end_row do
                math_rows[line] = true
            end
        end
    end
    local preview = ""
    for line, value in ipairs(split) do
        local trimmed = vim.trim(value)
        if preview == "" and trimmed ~= "" then
            preview = vim.fn.strcharpart(trimmed, 0, 100)
        end
        if cell.cell_type == "markdown" then
            local delimiter = value:match "^ ? ? ?(```+)" or value:match "^ ? ? ?(~~~+)"
            if math_rows[line] then
                previous = nil
            elseif delimiter then
                if not fence then
                    fence = delimiter
                elseif delimiter:sub(1, 1) == fence:sub(1, 1) and #delimiter >= #fence then
                    fence = nil
                end
                previous = nil
            elseif not fence then
                local marks, title = value:match "^ ? ? ?(#+)%s+(.+)$"
                if marks and #marks <= 6 then
                    headings[#headings + 1] =
                        { line = line, level = #marks, title = vim.trim(title:gsub("%s+#+%s*$", "")) }
                elseif previous and (trimmed:match "^===+$" or trimmed:match "^%-%-%-+$") then
                    headings[#headings + 1] =
                        { line = previous.line, level = trimmed:sub(1, 1) == "=" and 1 or 2, title = previous.text }
                end
                previous = trimmed ~= "" and not marks and { line = line, text = trimmed } or nil
            end
        end
    end
    saved = {
        source = cell.source,
        kind = cell.cell_type,
        headings = headings,
        preview = preview ~= "" and preview or "(empty cell)",
    }
    sources[cell] = saved
    return saved
end

function M.update(state)
    local prior = buffers[state.buf]
    local changed = not prior or #prior.snapshot ~= #state.doc.data.cells
    local snapshot = {}
    for index, cell in ipairs(state.doc.data.cells) do
        local span = state.spans[index]
        local entry = {
            cell = cell,
            source = cell.source,
            kind = cell.cell_type,
            start = span.start,
            source_row = span.source,
            finish = span.finish,
        }
        local old = prior and prior.snapshot[index]
        if
            not old
            or old.cell ~= cell
            or old.source ~= entry.source
            or old.kind ~= entry.kind
            or old.start ~= entry.start
            or old.source_row ~= entry.source_row
            or old.finish ~= entry.finish
        then
            changed = true
        end
        snapshot[index] = entry
    end
    if not changed then
        return prior, false
    end
    local entries, sections, stack, starts, levels = {}, {}, {}, {}, {}
    for index, cell in ipairs(state.doc.data.cells) do
        local info = source(cell)
        if #info.headings == 0 then
            entries[#entries + 1] = {
                cell = cell,
                index = index,
                line = 1,
                kind = cell.cell_type,
                title = type(cell.metadata.name) == "string" and cell.metadata.name or info.preview,
                depth = #stack + 1,
            }
        else
            local occurrences = {}
            for _, heading in ipairs(info.headings) do
                while #stack > 0 and stack[#stack].level >= heading.level do
                    table.remove(stack)
                end
                occurrences[heading.title] = (occurrences[heading.title] or 0) + 1
                local entry = {
                    cell = cell,
                    index = index,
                    line = heading.line,
                    kind = "heading",
                    title = heading.title,
                    level = heading.level,
                    depth = #stack + 1,
                    occurrence = occurrences[heading.title],
                }
                entries[#entries + 1] = entry
                sections[#sections + 1] = entry
                stack[#stack + 1] = entry
            end
        end
    end
    for number, section in ipairs(sections) do
        local span = state.spans[section.index]
        section.start = section.line == 1 and span.start or span.source + section.line - 1
        section.finish = state.spans[#state.spans].finish
        for after = number + 1, #sections do
            local following = sections[after]
            if following.level <= section.level then
                local next_span = state.spans[following.index]
                section.finish = (following.line == 1 and next_span.start or next_span.source + following.line - 1) - 1
                break
            end
        end
        starts[section.start + 1] = section
    end
    local depth = 0
    local count = #state.spans > 0 and state.spans[#state.spans].finish + 1 or 1
    for row = 1, (#sections > 0 and count or 0) do
        if starts[row] then
            depth = starts[row].depth
            levels[row] = ">" .. depth
        else
            levels[row] = depth
        end
    end
    local updated = {
        snapshot = snapshot,
        entries = entries,
        sections = sections,
        starts = starts,
        levels = levels,
        closed = prior and prior.closed or {},
        closed_by_win = prior and prior.closed_by_win or {},
        attached = prior and prior.attached or {},
    }
    buffers[state.buf] = updated
    return updated, true
end

function M.entries(state, filter)
    local model = M.update(state)
    local labels = require("notebook.status").labels(state)
    local result = {}
    for _, entry in ipairs(model.entries) do
        local error = state.states[entry.index] == "error" or state.states[entry.index] == "kernel error"
        for _, output in ipairs(entry.cell.outputs or {}) do
            error = error or output.output_type == "error"
        end
        local running = state.active and state.active.cell == entry.index
        if
            not filter
            or filter == "all"
            or filter == "headings" and entry.kind == "heading"
            or filter == "errors" and error
            or filter == "running" and running
        then
            result[#result + 1] = vim.tbl_extend("force", {}, entry, {
                status = labels[entry.index] or (error and "error" or nil),
                source = document.text(entry.cell.source),
                error = error,
            })
        end
    end
    return result
end

local function key(section)
    return tostring(section.cell) .. ":" .. section.title .. ":" .. section.occurrence
end

function M.capture(state, preferred)
    local model = buffers[state.buf]
    if not model then
        return {}
    end
    local wins = vim.fn.win_findbuf(state.buf)
    local current = api.nvim_get_current_win()
    local win = preferred or (api.nvim_win_get_buf(current) == state.buf and current or wins[1])
    local closed_state = win and (model.closed_by_win[win] or {}) or model.closed
    if win and vim.wo[win].foldexpr == expression and vim.wo[win].foldmethod == "expr" then
        api.nvim_win_call(win, function()
            for _, section in ipairs(model.sections) do
                local closed = vim.fn.foldclosed(section.start + 1)
                if closed == section.start + 1 then
                    closed_state[key(section)] = true
                elseif closed == -1 then
                    closed_state[key(section)] = nil
                end
            end
        end)
    end
    if win then
        model.closed_by_win[win] = closed_state
    end
    model.closed = closed_state
    local result = {}
    if not next(closed_state) then
        return result
    end
    for _, section in ipairs(model.sections) do
        if closed_state[key(section)] and cells.index(state.doc, section.cell) then
            result[#result + 1] = {
                cell = cells.reference(state.doc, assert(cells.index(state.doc, section.cell))),
                title = section.title,
                occurrence = section.occurrence,
            }
        end
    end
    return result
end

function M.capture_windows(state)
    local saved = {}
    local model = buffers[state.buf]
    if not model or not vim.b[state.buf].notebook_section_folds and not next(model.attached) then
        return saved
    end
    for _, win in ipairs(vim.fn.win_findbuf(state.buf)) do
        saved[win] = M.capture(state, win)
    end
    return saved
end

function M.foldexpr(line)
    local model = buffers[api.nvim_get_current_buf()]
    return model and model.levels[line] or 0
end

function M.foldtext()
    local model = buffers[api.nvim_get_current_buf()]
    local section = model and model.starts[vim.v.foldstart]
    if not section then
        return vim.fn.foldtext()
    end
    return "▸ " .. section.title .. " · " .. (vim.v.foldend - vim.v.foldstart + 1) .. " lines"
end

function M.attach_window(state, win)
    local model = M.update(state)
    if model.attached[win] and vim.wo[win].foldexpr == expression and vim.wo[win].foldmethod == "expr" then
        return
    end
    if not model.attached[win] then
        local original = {}
        for _, option in ipairs({ "foldmethod", "foldexpr", "foldtext", "foldenable", "foldlevel" }) do
            original[option] = vim.wo[win][option]
        end
        if original.foldexpr == expression then
            for _, donor in pairs(model.attached) do
                original = vim.tbl_extend("force", {}, donor)
                break
            end
        end
        model.attached[win] = original
        last_defaults = original
    end
    vim.b[state.buf].notebook_section_folds = true
    vim.wo[win].foldmethod = "expr"
    vim.wo[win].foldexpr = expression
    vim.wo[win].foldtext = "v:lua.require'notebook.outline'.foldtext()"
    vim.wo[win].foldenable = true
    vim.wo[win].foldlevel = 99
end

function M.detach_window(state, win)
    local model = buffers[state.buf]
    local original = model and model.attached[win]
    if not original then
        return
    end
    if api.nvim_win_is_valid(win) and vim.wo[win].foldexpr == expression then
        vim.wo[win].foldexpr = original.foldexpr
        vim.wo[win].foldmethod = original.foldmethod
        vim.wo[win].foldtext = original.foldtext
        vim.wo[win].foldlevel = original.foldlevel
        vim.wo[win].foldenable = original.foldenable
    end
    model.attached[win] = nil
end

function M.guard_window()
    local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
    if vim.wo[win].foldexpr ~= expression or buffers[buf] and vim.b[buf].notebook_section_folds then
        return
    end
    local previous = vim.fn.win_getid(vim.fn.winnr "#")
    local original
    for owner, model in pairs(buffers) do
        if model.attached[win] then
            M.detach_window({ buf = owner }, win)
            return
        end
        original = original or model.attached[previous]
    end
    original = original or last_defaults
    if original then
        vim.wo[win].foldexpr, vim.wo[win].foldmethod = original.foldexpr, original.foldmethod
        vim.wo[win].foldtext, vim.wo[win].foldlevel = original.foldtext, original.foldlevel
        vim.wo[win].foldenable = original.foldenable
    end
end

function M.enter(state)
    if not vim.b[state.buf].notebook_section_folds then
        return
    end
    local win = api.nvim_get_current_win()
    local saved = M.capture(state, win)
    M.restore(state, saved, win)
end

function M.restore(state, saved, only_win)
    local model = M.update(state)
    model.closed = {}
    for _, entry in ipairs(saved or {}) do
        local index = type(entry) == "table" and cells.resolve(state.doc, entry.cell)
        for _, section in ipairs(model.sections) do
            if section.index == index and section.title == entry.title and section.occurrence == entry.occurrence then
                model.closed[key(section)] = true
            end
        end
    end
    if next(model.closed) or next(model.attached) or vim.b[state.buf].notebook_section_folds then
        for _, win in ipairs(only_win and { only_win } or vim.fn.win_findbuf(state.buf)) do
            model.closed_by_win[win] = vim.tbl_extend("force", {}, model.closed)
            M.attach_window(state, win)
            api.nvim_win_call(win, function()
                vim.cmd "normal! zx"
                -- Children first, so closing a parent retains their individual state.
                for index = #model.sections, 1, -1 do
                    local section = model.sections[index]
                    if model.closed[key(section)] and section.finish > section.start then
                        vim.cmd((section.start + 1) .. "foldclose")
                    end
                end
            end)
        end
    end
end

function M.section_at(state, row)
    local model = M.update(state)
    local selected
    for _, section in ipairs(model.sections) do
        if row >= section.start and row <= section.finish then
            selected = section
        end
    end
    return selected
end

function M.fold(state, close)
    local selected = M.section_at(state, api.nvim_win_get_cursor(0)[1] - 1)
    assert(selected, "This cell is not inside a Markdown section")
    assert(selected.finish > selected.start, "This section has no content to fold")
    M.attach_window(state, api.nvim_get_current_win())
    if close then
        vim.cmd((selected.start + 1) .. "foldclose")
    elseif vim.fn.foldclosed(selected.start + 1) ~= -1 then
        vim.cmd((selected.start + 1) .. "foldopen!")
    end
    M.capture(state)
end

function M.clear(buf)
    local model = buffers[buf]
    if model then
        for _, win in ipairs(vim.tbl_keys(model.attached)) do
            M.detach_window({ buf = buf }, win)
        end
    end
    buffers[buf] = nil
end
return M
