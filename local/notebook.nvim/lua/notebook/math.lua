-- Display equations share Snacks' asynchronous conversion and content cache.
local M = {}
local sources = {}

function M.available()
    return rawget(_G, "Snacks")
        and Snacks.image
        and (vim.fn.executable "tectonic" == 1 or vim.fn.executable "pdflatex" == 1)
        and (vim.fn.executable "magick" == 1 or vim.fn.executable "convert" == 1)
end

-- Recognize standalone display blocks, never inline math or fenced code examples.
function M.find(lines)
    local entries, fence, opened = {}, nil, nil
    for row, line in ipairs(lines) do
        local delimiter = line:match "^%s*(```+)" or line:match "^%s*(~~~+)"
        if delimiter and not opened then
            if not fence then
                fence = delimiter
            elseif delimiter:sub(1, 1) == fence:sub(1, 1) and #delimiter >= #fence then
                fence = nil
            end
        elseif not fence then
            local text = vim.trim(line)
            if opened then
                local closing = opened.delimiter == "$$" and text:match "%$%$$"
                    or opened.delimiter == "\\[" and text:match "\\%]$"
                opened.parts[#opened.parts + 1] = line
                if closing then
                    entries[#entries + 1] = {
                        math = table.concat(opened.parts, "\n"),
                        row = opened.row,
                        end_row = row,
                        col = 0,
                        finish = #line,
                    }
                    opened = nil
                end
            elseif text:sub(1, 2) == "$$" or text:sub(1, 2) == "\\[" then
                local delim = text:sub(1, 2)
                local closed = #text > 3
                    and (delim == "$$" and text:sub(-2) == "$$" or delim == "\\[" and text:sub(-2) == "\\]")
                if closed then
                    entries[#entries + 1] = { math = text, row = row, end_row = row, col = 0, finish = #line }
                else
                    opened = { row = row, delimiter = delim, parts = { line } }
                end
            end
        end
    end
    return entries
end

function M.source(buf, expression)
    if not M.available() then
        return nil
    end
    local image = Snacks.image
    local color = Snacks.util.color "SnacksImageMath" or "#000000"
    local header = image.doc.get_header(buf)
    local key = expression .. "\0" .. color .. "\0" .. header .. "\0" .. vim.inspect(image.config.math.latex)
    if sources[key] and vim.fn.filereadable(sources[key]) == 1 then
        return sources[key]
    end
    local match = { content = expression, ext = "math.tex" }
    image.doc.transforms.latex(match, { buf = buf })
    local path = vim.fs.joinpath(image.config.cache, vim.fn.sha256(match.content) .. "-notebook.math.tex")
    if vim.fn.filereadable(path) == 0 then
        vim.fn.mkdir(image.config.cache, "p")
        local fd = assert(io.open(path, "w"))
        fd:write(match.content)
        fd:close()
    end
    sources[key] = path
    return path
end

return M
