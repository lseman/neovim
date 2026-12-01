local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local document = require "notebook.document"
local output = require "notebook.output"
local render = require "notebook.render"
local doc = { path = "cached.ipynb", data = { metadata = {}, cells = {} } }
for i = 1, 100 do
    doc.data.cells[i] = { cell_type = "code", source = "print(" .. i .. ")", outputs = {} }
end
local first = render.build(doc)
assert(render.stats(doc).built == 100)
local status = render.build(doc, { [50] = "running" })
assert(render.stats(doc).built == 100 and render.stats(doc).reused == 100, "status changes reuse every cell body")
assert(not vim.deep_equal(first, status))
output.apply(doc, 50, "stream", { name = "stdout", text = "hello" })
local changed = render.build(doc)
assert(render.stats(doc).built == 101, "one output update must rebuild only its cell")
assert(table.concat(changed, "\n"):find("hello", 1, true))
for _, i in ipairs({ 10, 20 }) do
    output.apply(
        doc,
        i,
        "display_data",
        { data = { ["text/plain"] = "before" }, transient = { display_id = "shared" } }
    )
end
render.build(doc)
local count = render.stats(doc).built
output.apply(
    doc,
    20,
    "update_display_data",
    { data = { ["text/plain"] = "after" }, transient = { display_id = "shared" } }
)
local displayed = render.build(doc)
assert(render.stats(doc).built == count + 2, "shared displays invalidate every affected cell")
assert(not table.concat(displayed, "\n"):find("before", 1, true))
assert(document.set_source(doc, 50, "updated source"))
local edited = render.build(doc)
assert(
    table.concat(edited, "\n"):find("updated source", 1, true) and not table.concat(edited, "\n"):find("hello", 1, true)
)
local built = render.stats(doc).built
local hidden = render.build(doc, {}, nil, { [50] = { collapsed = true } })
assert(render.stats(doc).built == built + 1, "collapsing output rebuilds only that cell")
assert(not table.concat(hidden, "\n"):find("outputs hidden", 1, true), "empty cells have no output placeholder")
render.invalidate(doc)
assert(vim.deep_equal(edited, render.build(doc)), "cached and uncached projections must match")
print "PASS: status-only reuse, single-cell invalidation, shared display updates, source edits, and uncached equivalence"
