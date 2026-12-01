local M = {}
local document = require "notebook.document"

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
        target[#target + 1] = ("… %d more output lines (retained in notebook)"):format(#source - count)
    end
    target[#target + 1] = delimiter
end

local function image(data, extension, cache)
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
    return "![Notebook image](<" .. file .. ">)", file
end

local function mime(target, bundle, opts, images)
    for _, entry in ipairs({ { "image/png", "png" }, { "image/jpeg", "jpg" } }) do
        if bundle[entry[1]] then
            local ok, result, file = pcall(image, bundle[entry[1]], entry[2], opts.cache)
            target[#target + 1] = ok and result or ("Image unavailable: " .. tostring(result))
            if ok then
                images[#images + 1] = { src = file, row = #target, col = 0, finish = #result }
            end
            return
        end
    end
    if bundle["text/markdown"] then
        vim.list_extend(target, lines(document.text(bundle["text/markdown"])))
    elseif bundle["text/latex"] then
        local math = document.text(bundle["text/latex"])
        if not math:match "^%s*%$" and not math:match "^%s*\\%[" then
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
                local ok, result = pcall(image, bundle[entry[1]], entry[2], opts.cache)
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

function M.build(doc, states, options)
    local opts = vim.tbl_extend("force", {
        cache = vim.fs.joinpath(vim.fn.stdpath "cache", "notebook.nvim", "images"),
        max_output_lines = 200,
    }, options or {})
    local target = { "# " .. vim.fs.basename(doc.path), "" }
    local spans = {}
    local images = {}
    local language = document.language(doc):gsub("[^%w_+-]", "")
    for index, cell in ipairs(doc.data.cells) do
        local status = states and states[index]
        local count = cell.execution_count
        local suffix = cell.cell_type == "code" and type(count) == "number" and (" · execution #" .. count) or ""
        if status then
            suffix = suffix .. " · " .. status
        end
        spans[index] = { start = #target }
        target[#target + 1] = ("## Cell %d · %s%s"):format(index, cell.cell_type, suffix)
        target[#target + 1] = ""
        spans[index].source = #target
        if cell.cell_type == "markdown" then
            markdown_images(target, markdown(cell, opts), doc, images)
        else
            fenced(target, document.text(cell.source), cell.cell_type == "code" and language or "text")
            spans[index].source = spans[index].source + 1
        end
        if cell.cell_type == "code" and #cell.outputs > 0 then
            target[#target + 1] = ""
            target[#target + 1] = "### Output"
            for _, output in ipairs(cell.outputs) do
                if output.output_type == "stream" then
                    fenced(target, document.text(output.text), "text", opts.max_output_lines)
                elseif output.output_type == "error" then
                    fenced(target, table.concat(output.traceback or {}, "\n"), "text", opts.max_output_lines)
                else
                    mime(target, output.data or {}, opts, images)
                end
            end
        end
        target[#target + 1] = ""
        spans[index].finish = #target - 1
    end
    if #doc.data.cells == 0 then
        target[#target + 1] = "This notebook has no cells."
    end
    return target, spans, images
end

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
