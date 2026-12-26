-- Resolve pytest node IDs from the syntax tree; execution belongs to the runner and debugger.
local M = {}

local function name_of(node, buf)
    local name = node:field("name")[1]
    return name and vim.treesitter.get_node_text(name, buf) or ""
end

-- Names of the enclosing test and its classes, outermost first. Empty selects the file.
function M.names(buf, row)
    local ok, parser = pcall(vim.treesitter.get_parser, buf, "python", { error = false })
    if not ok or not parser then
        return {}
    end
    parser:parse()
    -- A blank line belongs to the code above it.
    local line
    repeat
        line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
        row = row - 1
    until line:match "%S" or row < 0
    row = row + 1
    local node = vim.treesitter.get_node({
        bufnr = buf,
        pos = { row, #line:match "^%s*" },
        lang = "python",
        ignore_injections = true,
    })
    local names = {}
    while node do
        local kind = node:type()
        if kind == "decorated_definition" and #names == 0 then
            -- The cursor may be on a decorator, outside the definition it decorates.
            local definition = node:field("definition")[1]
            local name = definition and name_of(definition, buf) or ""
            if name:match "^test" or name:match "^Test" then
                names = { name }
            end
        elseif kind == "function_definition" then
            -- Pytest collects only the outermost function; helpers nested in it do not count.
            local name = name_of(node, buf)
            names = name:match "^test" and { name } or {}
        elseif kind == "class_definition" then
            local name = name_of(node, buf)
            if #names > 0 or name:match "^Test" then
                table.insert(names, 1, name)
            end
        end
        node = node:parent()
    end
    return names
end

function M.target(buf, scope)
    local path = vim.api.nvim_buf_get_name(buf)
    if path == "" then
        vim.notify("Save the file before running its tests", vim.log.levels.WARN)
        return
    end
    path = vim.fn.fnamemodify(path, ":p")
    local names = scope == "file" and {} or M.names(buf, vim.api.nvim_win_get_cursor(0)[1] - 1)
    return table.concat(vim.list_extend({ path }, names), "::")
end

return M
