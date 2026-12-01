-- Run: nvim --headless -u NONE -i NONE -l tests/notebook/model.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local document = require "notebook.document"
local output = require "notebook.output"
local render = require "notebook.render"
local temp = vim.fn.tempname()
vim.fn.mkdir(temp, "p")
local path = temp .. "/round trip.ipynb"
local data = {
    nbformat = 4,
    nbformat_minor = 5,
    metadata = { language_info = { name = "python" }, custom = { keep = true } },
    extra = { also_keep = true },
    cells = {
        {
            id = "markdown",
            cell_type = "markdown",
            metadata = { tags = { "keep" } },
            source = { "# Heading\n", "$$x^2$$" },
        },
        {
            id = "code",
            cell_type = "code",
            metadata = vim.empty_dict(),
            source = "print('```')",
            execution_count = vim.NIL,
            outputs = {},
        },
        {
            id = "other",
            cell_type = "code",
            metadata = vim.empty_dict(),
            source = "2",
            execution_count = vim.NIL,
            outputs = {},
        },
    },
}
vim.fn.writefile({ vim.json.encode(data) }, path)
local doc = document.load(path)
assert(document.text(doc.data.cells[1].source) == "# Heading\n$$x^2$$")
output.apply(doc, 2, "execute_input", { execution_count = 1 })
output.apply(doc, 2, "stream", { name = "stdout", text = "first" })
output.apply(doc, 2, "stream", { name = "stdout", text = " second" })
assert(#doc.data.cells[2].outputs == 1 and doc.data.cells[2].outputs[1].text == "first second")
output.apply(doc, 2, "clear_output", { wait = true })
assert(#doc.data.cells[2].outputs == 1, "deferred clears retain existing output until replacement")
output.apply(doc, 2, "display_data", { data = { ["text/plain"] = "before" }, transient = { display_id = "shared" } })
output.apply(doc, 3, "display_data", { data = { ["text/plain"] = "before" }, transient = { display_id = "shared" } })
output.apply(
    doc,
    3,
    "update_display_data",
    { data = { ["text/plain"] = "after" }, transient = { display_id = "shared" } }
)
assert(#doc.data.cells[2].outputs == 1)
assert(doc.data.cells[2].outputs[1].data["text/plain"] == "after")
assert(doc.data.cells[3].outputs[1].data["text/plain"] == "after", "display updates reach every matching output")
local png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGMwaLgAAAJkAYHZ8Z5+AAAAAElFTkSuQmCC"
output.apply(doc, 2, "display_data", { data = { ["image/png"] = png }, metadata = vim.empty_dict() })
local lines, spans = render.build(doc, {}, { cache = temp .. "/images" })
local text = table.concat(lines, "\n")
assert(text:find("# Heading", 1, true) and text:find("$$x^2$$", 1, true))
assert(text:find("````python", 1, true), "embedded fences cannot break the code cell")
assert(text:find("![Notebook image]", 1, true) and #vim.fn.glob(temp .. "/images/*.png", false, true) == 1)
assert(render.cell_at(spans, spans[2].source) == 2)
local original_hash, hashes = vim.fn.sha256, 0
vim.fn.sha256 = function(...)
    hashes = hashes + 1
    return original_hash(...)
end
output.apply(doc, 2, "stream", { name = "stdout", text = "more output after the image" })
lines, spans = render.build(doc, {}, { cache = temp .. "/images" })
vim.fn.sha256 = original_hash
assert(hashes == 0, "new text after an existing image must not rehash its unchanged MIME data")

local api = vim.api
local buf = api.nvim_get_current_buf()
render.apply(buf, lines)
local image_row
for row, line in ipairs(lines) do
    if line:find("![Notebook image]", 1, true) then
        image_row = row - 1
    end
end
local namespace = api.nvim_create_namespace "NotebookProjectionRegression"
local mark = api.nvim_buf_set_extmark(buf, namespace, image_row, 0, {
    end_row = image_row,
    end_col = #lines[image_row + 1],
    invalidate = true,
})
local changed_lines = 0
api.nvim_buf_attach(buf, false, {
    on_lines = function(_, _, _, first, last, added)
        changed_lines = changed_lines + math.max(last - first, added - first)
    end,
})
local updated = render.build(doc, { [2] = "running" }, { cache = temp .. "/images" })
render.apply(buf, updated)
assert(changed_lines == 1, "a status update must change just its header")
local position = api.nvim_buf_get_extmark_by_id(buf, namespace, mark, { details = true })
assert(position[1] == image_row and not position[3].invalid, "unchanged image anchors survive status updates")
local tick = api.nvim_buf_get_changedtick(buf)
assert(
    not render.apply(buf, updated) and api.nvim_buf_get_changedtick(buf) == tick,
    "unchanged views are not rewritten"
)
for _, target in ipairs({ { "first", "last" }, { "new", "first", "last", "tail" }, { "first" }, { "" } }) do
    render.apply(buf, target)
    assert(
        vim.deep_equal(api.nvim_buf_get_lines(buf, 0, -1, false), target),
        "incremental insert/delete ranges remain correct"
    )
end
document.save(doc)
local saved = document.load(path).data
assert(saved.extra.also_keep and saved.metadata.custom.keep and saved.cells[1].metadata.tags[1] == "keep")
assert(saved.cells[2].id == "code" and saved.cells[2].execution_count == 1)
assert(saved.cells[2].outputs[1].transient == nil, "transient display ids must not enter notebook JSON")
assert(document.set_source(doc, 2, "print(42)"))
assert(#doc.data.cells[2].outputs == 0 and doc.data.cells[2].execution_count == vim.NIL)
vim.fn.writefile({ "external change" }, path)
assert(not pcall(document.save, doc), "external edits must not be overwritten")
assert(vim.fn.readfile(path)[1] == "external change")
assert(#vim.fn.glob(path .. ".notebook-*", false, true) == 0)
vim.fn.delete(temp, "rf")
print "PASS: notebook round-trip metadata, streams, deferred clears, display updates, fences, images, and external-edit protection"
