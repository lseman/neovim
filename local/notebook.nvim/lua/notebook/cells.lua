-- Cell transactions retain object identity, so editors and later kernel results survive moves.
local M = {}
local document = require "notebook.document"
local serial = 0
local source_hashes = setmetatable({}, { __mode = "k" })

local function source_hash(cell)
    local saved = source_hashes[cell]
    if not saved or saved.source ~= cell.source then
        saved = { source = cell.source, hash = vim.fn.sha256(document.text(cell.source)) }
        source_hashes[cell] = saved
    end
    return saved.hash
end

function M.index(doc, cell)
    for index, candidate in ipairs(doc.data.cells) do
        if candidate == cell then
            return index
        end
    end
end

function M.reference(doc, index)
    local cell = assert(doc.data.cells[index], "Cell no longer exists")
    return { id = cell.id, index = index, kind = cell.cell_type, source = source_hash(cell) }
end

function M.resolve(doc, ref)
    if type(ref) ~= "table" then
        return nil
    end
    local found = {}
    for index, cell in ipairs(doc.data.cells) do
        if ref.id and cell.id == ref.id then
            found[#found + 1] = index
        end
    end
    if #found == 1 then
        return found[1]
    end
    local function matches(cell)
        return cell and cell.cell_type == ref.kind and source_hash(cell) == ref.source
    end
    if matches(doc.data.cells[ref.index]) then
        return ref.index
    end
    local candidate
    for index, cell in ipairs(doc.data.cells) do
        if matches(cell) then
            if candidate then
                return nil
            end
            candidate = index
        end
    end
    return candidate
end

local function id(doc)
    local used = {}
    for _, cell in ipairs(doc.data.cells) do
        if cell.id then
            used[cell.id] = true
        end
    end
    local value
    repeat
        serial = serial + 1
        value = vim.fn.sha256(tostring(vim.uv.hrtime()) .. ":" .. serial):sub(1, 24)
    until not used[value]
    return value
end

local function kind(value)
    assert(vim.tbl_contains({ "code", "markdown", "raw" }, value), "Cell type must be code, markdown, or raw")
    return value
end

local function empty(doc, cell_type)
    local cell = { id = id(doc), cell_type = kind(cell_type), metadata = vim.empty_dict(), source = "" }
    if cell_type == "code" then
        cell.outputs, cell.execution_count = {}, vim.NIL
    end
    return cell
end

local function clear(cell)
    if cell.cell_type == "code" then
        cell.outputs, cell.execution_count = {}, vim.NIL
    end
end

local function restore(cell, data)
    for key in pairs(cell) do
        cell[key] = nil
    end
    for key, value in pairs(vim.deepcopy(data)) do
        cell[key] = value
    end
    document.touch(cell)
end

function M.history(doc, limit)
    doc.saved_model = doc.saved_model or document.model_hash(doc.data)
    return { doc = doc, undo = {}, redo = {}, limit = limit or 100 }
end

function M.apply(history, operation, index, args)
    local doc = history.doc
    args = args or {}
    local list = doc.data.cells
    local cell = list[index]
    local record =
        { label = operation, before = vim.list_extend({}, list), before_cells = {}, after_cells = {}, selected = index }
    local function changing(target)
        if not record.before_cells[target] then
            record.before_cells[target] = vim.deepcopy(target)
        end
    end
    local ok, selected = pcall(function()
        if operation == "add" then
            local at = #list == 0 and 1 or math.max(1, math.min(#list + 1, index + (args.above and 0 or 1)))
            table.insert(list, at, empty(doc, args.kind or "code"))
            return at
        end
        assert(cell, "Notebook has no selected cell")
        if operation == "delete" then
            table.remove(list, index)
            return math.min(index, #list)
        elseif operation == "duplicate" then
            local copy = vim.deepcopy(cell)
            copy.id = id(doc)
            clear(copy)
            table.insert(list, index + 1, copy)
            return index + 1
        elseif operation == "move" then
            local at = math.max(1, math.min(#list, index + args.direction))
            if at == index then
                return nil
            end
            table.remove(list, index)
            table.insert(list, at, cell)
            return at
        elseif operation == "type" then
            local cell_type = kind(args.kind)
            if cell.cell_type == cell_type then
                return nil
            end
            changing(cell)
            cell.cell_type = cell_type
            if cell_type == "code" then
                clear(cell)
            else
                cell.outputs, cell.execution_count = nil, nil
            end
            if cell_type ~= "markdown" then
                cell.attachments = nil
            end
            return index
        elseif operation == "split" then
            local source = vim.split(document.text(cell.source), "\n", { plain = true })
            local line = math.max(1, math.min(#source, args.line or 1))
            local col = math.max(0, math.min(#source[line], args.col or 0))
            local before, after = {}, {}
            for row = 1, line - 1 do
                before[#before + 1] = source[row]
            end
            before[#before + 1] = source[line]:sub(1, col)
            after[#after + 1] = source[line]:sub(col + 1)
            for row = line + 1, #source do
                after[#after + 1] = source[row]
            end
            local copy = vim.deepcopy(cell)
            copy.id, copy.source = id(doc), table.concat(after, "\n")
            clear(copy)
            changing(cell)
            cell.source = table.concat(before, "\n")
            clear(cell)
            table.insert(list, index + 1, copy)
            return index + 1
        elseif operation == "merge" then
            local next_cell = assert(list[index + 1], "There is no next cell to merge")
            assert(cell.cell_type == next_cell.cell_type, "Merge cells of the same type")
            for name, attachment in pairs(next_cell.attachments or {}) do
                assert(
                    not cell.attachments
                        or not cell.attachments[name]
                        or vim.deep_equal(cell.attachments[name], attachment),
                    "Attachments with the same name differ; rename them before merging"
                )
            end
            changing(cell)
            cell.source = document.text(cell.source) .. "\n\n" .. document.text(next_cell.source)
            local tags, seen = {}, {}
            for _, metadata in ipairs({ cell.metadata, next_cell.metadata }) do
                for _, tag in ipairs(metadata.tags or {}) do
                    if not seen[tag] then
                        tags[#tags + 1], seen[tag] = tag, true
                    end
                end
            end
            cell.metadata = vim.tbl_deep_extend("keep", vim.deepcopy(cell.metadata), vim.deepcopy(next_cell.metadata))
            if #tags > 0 then
                cell.metadata.tags = tags
            end
            if next_cell.attachments then
                cell.attachments = vim.tbl_extend("keep", cell.attachments or {}, vim.deepcopy(next_cell.attachments))
            end
            for key, value in pairs(next_cell) do
                if cell[key] == nil and key ~= "id" and key ~= "outputs" and key ~= "execution_count" then
                    cell[key] = vim.deepcopy(value)
                end
            end
            clear(cell)
            table.remove(list, index + 1)
            return index
        elseif operation == "source" then
            if document.text(cell.source) == args.source then
                return nil
            end
            changing(cell)
            document.set_source(doc, index, args.source)
            return index
        elseif operation == "clear" then
            if #cell.outputs == 0 and (cell.execution_count == nil or cell.execution_count == vim.NIL) then
                return nil
            end
            changing(cell)
            clear(cell)
            return index
        end
        error("Unknown cell operation: " .. tostring(operation))
    end)
    if not ok then
        for target, data in pairs(record.before_cells) do
            restore(target, data)
        end
        doc.data.cells = record.before
        error(selected)
    end
    if selected == nil then
        return nil
    end
    record.after = vim.list_extend({}, doc.data.cells)
    record.result = selected
    for target in pairs(record.before_cells) do
        document.touch(target)
        record.after_cells[target] = vim.deepcopy(target)
    end
    history.undo[#history.undo + 1] = record
    if #history.undo > history.limit then
        table.remove(history.undo, 1)
    end
    history.redo = {}
    doc.dirty = true
    return selected, record.before, record.before_cells
end

local function travel(history, from, to, side)
    local record = table.remove(history[from])
    assert(record, from == "undo" and "Nothing to undo in this notebook" or "Nothing to redo in this notebook")
    local before = history.doc.data.cells
    for cell, data in pairs(record[side .. "_cells"]) do
        restore(cell, data)
    end
    history.doc.data.cells = vim.list_extend({}, record[side])
    history[to][#history[to] + 1] = record
    document.check_dirty(history.doc)
    local selected = side == "before" and record.selected or record.result
    return math.min(selected, #history.doc.data.cells), before, record[side .. "_cells"]
end

function M.undo(history)
    return travel(history, "undo", "redo", "before")
end
function M.redo(history)
    return travel(history, "redo", "undo", "after")
end

return M
