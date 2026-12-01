local M = {}
local document = require "notebook.document"
local tables = require "notebook.tables"
local terminal = require "notebook.terminal"
local caches = setmetatable({}, { __mode = "k" })
local image_sources = setmetatable({}, { __mode = "k" })

local function lines(text)
    return vim.split(text:gsub("\r\n", "\n"):gsub("\r", "\n"), "\n", { plain = true })
end

local function fence(text)
    local size = 3
    for run in text:gmatch "`+" do
        size = math.max(size, #run + 1)
    end
    return string.rep("`", size)
end

local function clean(text)
    return text:gsub("\27%[[%d;?]*[ -/]*[@-~]", "")
end

local function fenced(target, text, language, max_lines)
    text = clean(text)
    local delimiter = fence(text)
    target[#target + 1] = delimiter .. (language or "text")
    local source = lines(text)
    local count = math.min(#source, max_lines or #source)
    for i = 1, count do
        target[#target + 1] = source[i]
    end
    if count < #source then
        target[#target + 1] = ("… %d more output lines · :NotebookOutputExpand"):format(#source - count)
    end
    target[#target + 1] = delimiter
end

local function image(data, extension, cache, owner)
    local key = cache .. "/" .. extension
    local saved = image_sources[owner] and image_sources[owner][key]
    if saved and saved.data == data then
        return saved.markdown, saved.file
    end
    local original = data
    data = document.text(data):gsub("%s", "")
    local file = vim.fs.joinpath(cache, vim.fn.sha256(data) .. "." .. extension)
    if vim.fn.filereadable(file) == 0 then
        local decoded = vim.base64.decode(data)
        vim.fn.mkdir(cache, "p")
        local fd = assert(vim.uv.fs_open(file, "w", 384))
        local ok, err = pcall(function()
            local offset = 0
            while offset < #decoded do
                local count = assert(vim.uv.fs_write(fd, decoded:sub(offset + 1), offset))
                assert(count > 0, "Unable to cache notebook image")
                offset = offset + count
            end
        end)
        vim.uv.fs_close(fd)
        assert(ok, err)
    end
    local markdown = "![Notebook image](<" .. file .. ">)"
    image_sources[owner] = image_sources[owner] or {}
    image_sources[owner][key] = { data = original, markdown = markdown, file = file }
    return markdown, file
end

local function mime(target, bundle, opts, images, found, output_index)
    for _, entry in ipairs({ { "image/png", "png" }, { "image/jpeg", "jpg" } }) do
        if bundle[entry[1]] then
            local ok, result, file = pcall(image, bundle[entry[1]], entry[2], opts.cache, bundle)
            target[#target + 1] = ok and result or ("Image unavailable: " .. tostring(result))
            if ok then
                images[#images + 1] = { src = file, row = #target, col = 0, finish = #result }
            end
            return
        end
    end
    local html_tables = tables.from_bundle(bundle)
    if #html_tables > 0 then
        for number, data in ipairs(html_tables) do
            local first = #target + 1
            vim.list_extend(
                target,
                tables.format(data, {
                    markdown = true,
                    rows = opts.max_table_rows,
                    columns = opts.max_table_columns,
                    cell_width = opts.max_table_cell_width,
                })
            )
            found[#found + 1] = { row = first, finish = #target, output = output_index, number = number, data = data }
            target[#target + 1] = ""
        end
    elseif bundle["text/markdown"] then
        vim.list_extend(target, lines(document.text(bundle["text/markdown"])))
    elseif bundle["text/latex"] then
        local math = document.text(bundle["text/latex"])
        math = vim.trim(math)
        if math:sub(1, 1) == "$" and math:sub(1, 2) ~= "$$" and math:sub(-1) == "$" then
            math = "$$\n" .. math:sub(2, -2) .. "\n$$"
        elseif math:sub(1, 2) == "\\(" and math:sub(-2) == "\\)" then
            math = "$$\n" .. math:sub(3, -3) .. "\n$$"
        elseif math:sub(1, 2) ~= "$$" and math:sub(1, 2) ~= "\\[" then
            math = "$$\n" .. math .. "\n$$"
        end
        vim.list_extend(target, lines(math))
    elseif bundle["text/plain"] then
        fenced(target, document.text(bundle["text/plain"]), "text", opts.max_output_lines)
    elseif bundle["application/json"] then
        fenced(target, vim.json.encode(bundle["application/json"]), "json", opts.max_output_lines)
    elseif bundle["text/html"] then
        -- Preserve HTML in the notebook; show its source without executing it.
        fenced(target, document.text(bundle["text/html"]), "html", opts.max_output_lines)
    else
        target[#target + 1] = "Output MIME types: " .. table.concat(vim.tbl_keys(bundle), ", ")
    end
end

local function markdown(cell, opts)
    local text = document.text(cell.source)
    return text:gsub("attachment:([^%)%s>]+)", function(name)
        local bundle = (cell.attachments or {})[name]
        for _, entry in ipairs({ { "image/png", "png" }, { "image/jpeg", "jpg" } }) do
            if bundle and bundle[entry[1]] then
                local ok, result = pcall(image, bundle[entry[1]], entry[2], opts.cache, bundle)
                if ok then
                    return result:match "<(.+)>" or ("attachment:" .. name)
                end
            end
        end
        return "attachment:" .. name
    end)
end

local function markdown_images(target, text, doc, images)
    local block
    for _, line in ipairs(lines(text)) do
        target[#target + 1] = line
        local delimiter = line:match "^%s*(```+)" or line:match "^%s*(~~~+)"
        if delimiter then
            if not block then
                block = delimiter
            elseif delimiter:sub(1, 1) == block:sub(1, 1) and #delimiter >= #block then
                block = nil
            end
        elseif not block then
            for first, src, last in line:gmatch "()!%[[^%]]*%]%(([^%)]+)%)()" do
                src = src:match "^<(.*)>$" or src
                if not src:match "^%a[%w+.-]*:" then
                    local path = src:sub(1, 1) == "/" and src or vim.fs.joinpath(vim.fs.dirname(doc.path), src)
                    if vim.fn.filereadable(path) == 1 then
                        images[#images + 1] = { src = path, row = #target, col = first - 1, finish = last - 1 }
                    end
                end
            end
        end
    end
end

local function body(doc, cell, language, opts, view)
    local target, images, highlights, found = {}, {}, {}, {}
    local output_start
    if view.expanded then
        opts = vim.tbl_extend("force", opts, {
            max_output_lines = math.huge,
            max_table_rows = math.huge,
            max_table_columns = math.huge,
            max_table_cell_width = math.huge,
        })
    end
    local source = 0
    if cell.cell_type == "markdown" then
        markdown_images(target, markdown(cell, opts), doc, images)
    else
        fenced(target, document.text(cell.source), cell.cell_type == "code" and language or "text")
        source = 1
    end
    if cell.cell_type == "code" and #cell.outputs > 0 then
        target[#target + 1] = ""
        output_start = #target
        target[#target + 1] = view.collapsed
                and ("### Output · %d %s hidden · :NotebookOutputToggle"):format(
                    #cell.outputs,
                    #cell.outputs == 1 and "output" or "outputs"
                )
            or "### Output"
        for output_index, output in ipairs(view.collapsed and {} or cell.outputs) do
            if output.output_type == "stream" then
                local text, marks, total = terminal.view(output, opts.max_output_lines)
                local delimiter = fence(table.concat(text, "\n"))
                target[#target + 1] = delimiter .. "text"
                local offset = #target
                vim.list_extend(target, text)
                for _, mark in ipairs(marks) do
                    highlights[#highlights + 1] = {
                        row = offset + mark.row,
                        col = mark.col,
                        finish = mark.finish,
                        style = mark.style,
                    }
                end
                if total > #text then
                    target[#target + 1] = ("… %d more output lines · :NotebookOutputExpand"):format(total - #text)
                end
                target[#target + 1] = delimiter
            elseif output.output_type == "error" then
                fenced(target, table.concat(output.traceback or {}, "\n"), "text", opts.max_output_lines)
            else
                mime(target, output.data or {}, opts, images, found, output_index)
            end
        end
    end
    if opts.math ~= false then
        vim.list_extend(images, require("notebook.math").find(target))
    end
    target[#target + 1] = ""
    return {
        lines = target,
        images = images,
        highlights = highlights,
        source = source,
        output = output_start,
        tables = found,
    }
end

function M.invalidate(doc)
    caches[doc] = nil
end

function M.stats(doc)
    local cache = caches[doc]
    return cache and { built = cache.built, reused = cache.reused } or { built = 0, reused = 0 }
end

function M.build(doc, states, options, views)
    local opts = vim.tbl_extend("force", {
        cache = vim.fs.joinpath(vim.fn.stdpath "cache", "notebook.nvim", "images"),
        max_output_lines = 200,
        max_table_rows = 20,
        max_table_columns = 8,
        max_table_cell_width = 24,
    }, options or {})
    local cache = caches[doc]
    if
        not cache
        or cache.path ~= doc.path
        or cache.directory ~= opts.cache
        or cache.limit ~= opts.max_output_lines
        or cache.math ~= opts.math
        or cache.table_rows ~= opts.max_table_rows
        or cache.table_columns ~= opts.max_table_columns
        or cache.table_width ~= opts.max_table_cell_width
    then
        cache = {
            cells = setmetatable({}, { __mode = "k" }),
            path = doc.path,
            directory = opts.cache,
            limit = opts.max_output_lines,
            math = opts.math,
            table_rows = opts.max_table_rows,
            table_columns = opts.max_table_columns,
            table_width = opts.max_table_cell_width,
            built = 0,
            reused = 0,
        }
        caches[doc] = cache
    end
    local target = { "# " .. vim.fs.basename(doc.path), "" }
    local spans, images, highlights, found = {}, {}, {}, {}
    local language = document.language(doc):gsub("[^%w_+-]", "")
    for index, cell in ipairs(doc.data.cells) do
        local view = views and views[index] or {}
        local saved = cache.cells[cell]
        if
            not saved
            or saved.revision ~= document.revision(cell)
            or saved.language ~= language
            or saved.kind ~= cell.cell_type
            or saved.source ~= cell.source
            or saved.outputs ~= cell.outputs
            or saved.attachments ~= cell.attachments
            or saved.collapsed ~= (view.collapsed == true)
            or saved.expanded ~= (view.expanded == true)
        then
            saved = {
                revision = document.revision(cell),
                kind = cell.cell_type,
                language = language,
                source = cell.source,
                outputs = cell.outputs,
                attachments = cell.attachments,
                collapsed = view.collapsed == true,
                expanded = view.expanded == true,
                body = body(doc, cell, language, opts, view),
            }
            cache.cells[cell] = saved
            cache.built = cache.built + 1
        else
            cache.reused = cache.reused + 1
        end
        local status, count = states and states[index], cell.execution_count
        local suffix = cell.cell_type == "code" and type(count) == "number" and (" · execution #" .. count) or ""
        if status then
            suffix = suffix .. " · " .. status
        end
        local start = #target
        target[#target + 1] = ("## Cell %d · %s%s"):format(index, cell.cell_type, suffix)
        target[#target + 1] = ""
        local offset = #target
        local cached = saved.body
        vim.list_extend(target, cached.lines)
        spans[index] = {
            start = start,
            source = offset + cached.source,
            finish = #target - 1,
            output = cached.output and offset + cached.output or nil,
        }
        for _, entry in ipairs(cached.tables) do
            found[#found + 1] = vim.tbl_extend(
                "force",
                {},
                entry,
                { cell = index, row = offset + entry.row, finish = offset + entry.finish }
            )
        end
        for _, entry in ipairs(cached.images) do
            local placement = vim.tbl_extend("force", {}, entry)
            placement.row = offset + entry.row
            placement.end_row = offset + (entry.end_row or entry.row)
            images[#images + 1] = placement
        end
        for _, entry in ipairs(cached.highlights) do
            highlights[#highlights + 1] = vim.tbl_extend("force", {}, entry, { row = offset + entry.row })
        end
    end
    if #doc.data.cells == 0 then
        target[#target + 1] = "This notebook has no cells."
    end
    return target, spans, images, highlights, found
end

local namespace = vim.api.nvim_create_namespace "notebook.ansi"
local groups = {}
local decorations = {}
function M.decorate(buf, highlights)
    decorations[buf] = highlights or {}
    local defined = {}
    vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
    for _, mark in ipairs(highlights or {}) do
        local key = vim.inspect(mark.style)
        local name = groups[key]
        if not name then
            name = "NotebookAnsi" .. vim.fn.sha256(key):sub(1, 16)
            groups[key] = name
        end
        if not defined[name] then
            vim.api.nvim_set_hl(0, name, mark.style)
            defined[name] = true
        end
        vim.api.nvim_buf_set_extmark(buf, namespace, mark.row - 1, mark.col, {
            end_col = mark.finish,
            hl_group = name,
            priority = 220,
        })
    end
end

local group = vim.api.nvim_create_augroup("NotebookOutputColors", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
        for buf, highlights in pairs(decorations) do
            if vim.api.nvim_buf_is_valid(buf) then
                M.decorate(buf, highlights)
            end
        end
    end,
})
vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
    group = group,
    callback = function(event)
        decorations[event.buf] = nil
    end,
})

function M.cell_at(spans, row)
    for index, span in ipairs(spans) do
        if row >= span.start and row <= span.finish then
            return index
        end
    end
    return #spans > 0 and 1 or nil
end

-- Apply disjoint line changes, leaving unchanged source/output extmarks intact.
function M.apply(buf, target)
    local before = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    if vim.deep_equal(before, target) then
        return false
    end
    local changes = vim.text.diff(table.concat(before, "\n") .. "\n", table.concat(target, "\n") .. "\n", {
        result_type = "indices",
        algorithm = "histogram",
        linematch = 60,
    })
    -- Later hunks first: earlier line offsets remain valid during application.
    for index = #changes, 1, -1 do
        local change = changes[index]
        local start = change[2] == 0 and change[1] or change[1] - 1
        local replacement = {}
        for row = change[3], change[3] + change[4] - 1 do
            replacement[#replacement + 1] = target[row]
        end
        vim.api.nvim_buf_set_lines(buf, start, start + change[2], false, replacement)
    end
    return true
end

return M
