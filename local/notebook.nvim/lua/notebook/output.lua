-- Jupyter IOPub messages update the notebook object, not the view buffer.
local M = {}
local document = require "notebook.document"
local terminal = require "notebook.terminal"

local function clear(doc, index)
    doc.data.cells[index].outputs = {}
    document.touch(doc.data.cells[index])
    doc.clear = doc.clear or {}
    doc.clear[index] = nil
    for id, entries in pairs(doc.displays or {}) do
        doc.displays[id] = vim.tbl_filter(function(entry)
            return entry.cell ~= index
        end, entries)
    end
end

function M.apply(doc, index, kind, content)
    local cell = doc.data.cells[index]
    if kind == "execute_input" then
        cell.execution_count = content.execution_count
    elseif kind == "clear_output" then
        if content.wait then
            doc.clear = doc.clear or {}
            doc.clear[index] = true
        else
            clear(doc, index)
        end
    elseif kind == "update_display_data" then
        local id = (content.transient or {}).display_id
        for _, entry in ipairs(id and (doc.displays or {})[id] or {}) do
            entry.output.data = vim.deepcopy(content.data)
            entry.output.metadata = vim.deepcopy(content.metadata or vim.empty_dict())
            document.touch(doc.data.cells[entry.cell])
        end
    elseif vim.tbl_contains({ "stream", "display_data", "execute_result", "error" }, kind) then
        if doc.clear and doc.clear[index] then
            clear(doc, index)
        end
        local output
        if kind == "stream" then
            local previous = cell.outputs[#cell.outputs]
            if previous and previous.output_type == "stream" and previous.name == content.name then
                terminal.append(previous, content.text)
            else
                output = { output_type = kind, name = content.name, text = content.text }
            end
        elseif kind == "error" then
            output =
                { output_type = kind, ename = content.ename, evalue = content.evalue, traceback = content.traceback }
        else
            output = {
                output_type = kind,
                data = vim.deepcopy(content.data),
                metadata = vim.deepcopy(content.metadata or vim.empty_dict()),
            }
            if kind == "execute_result" then
                output.execution_count = content.execution_count
                cell.execution_count = content.execution_count
            end
        end
        if output then
            cell.outputs[#cell.outputs + 1] = output
            local id = (content.transient or {}).display_id
            if id then
                doc.displays = doc.displays or {}
                doc.displays[id] = doc.displays[id] or {}
                table.insert(doc.displays[id], { cell = index, output = output })
            end
        end
    else
        return false
    end
    document.touch(cell)
    doc.dirty = true
    return true
end

function M.clear(doc, index)
    clear(doc, index)
    doc.data.cells[index].execution_count = vim.NIL
    doc.dirty = true
end

return M
