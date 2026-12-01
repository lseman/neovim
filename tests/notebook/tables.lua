local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local tables = require "notebook.tables"
local html = table.concat(vim.fn.readfile(root .. "/tests/fixtures/dataframe.html"), "\n")
local parsed = tables.parse(html)
assert(#parsed == 1)
local data = parsed[1]
assert(#data.headers == 5 and #data.rows == 3, "DataFrame index must remain a column")
assert(data.headers[2] == "name" and data.rows[1][2] == "Alice & Bob")
assert(data.rows[2][2] == "Chloé" and data.rows[3][2] == "Dana")
assert(data.rows[1][5] == "A < B | C" and data.rows[3][5] == "bold line two")
local full = table.concat(tables.format(data), "\n")
assert(full:find("long value that must remain intact in the full table view", 1, true))
local preview = table.concat(tables.format(data, { markdown = true, rows = 2, columns = 5, cell_width = 14 }), "\n")
assert(preview:find("Showing 2/3 rows", 1, true) and preview:find("A &lt; B \\| C", 1, true))
assert(preview:find("values shortened", 1, true))
local unicode = tables.format({ headers = { "漢字" }, rows = { { "東京の長い名前" } } }, { cell_width = 5 })
assert(unicode[3]:find("東京…", 1, true), "truncate at UTF-8 boundaries and display-cell widths")
local merged = tables.parse([[<table><thead>
<tr><th rowspan="2">group</th><th colspan="2">values</th></tr>
<tr><th>A</th><th>B</th></tr></thead><tbody>
<tr><th rowspan="2">east</th><td>1</td><td>2</td></tr>
<tr><td>3</td><td>4</td></tr></tbody></table>]])[1]
assert(vim.deep_equal(merged.headers, { "group", "values / A", "values / B" }))
assert(vim.deep_equal(merged.rows[2], { "east", "3", "4" }), "rowspans must preserve row alignment")
assert(#tables.parse('<script>"<table><tr><td>fake</td></tr></table>"</script>' .. html .. html) == 2)
assert(#tables.parse '<table><tr><td colspan="999999999">bad</td></tr></table>' == 0)
assert(#tables.parse "<p>No table</p>" == 0 and #tables.parse "<table><tr><td>unfinished" == 0)
local large = {
    '<table><thead><tr><th>group</th><th>value</th></tr></thead><tbody><tr><th rowspan="300">same</th><td>1</td></tr>',
}
for i = 2, 300 do
    large[#large + 1] = "<tr><td>" .. i .. "</td></tr>"
end
large[#large + 1] = "</tbody></table>"
local grouped = tables.parse(table.concat(large))[1]
assert(
    #grouped.rows == 300 and grouped.rows[300][1] == "same" and grouped.rows[300][2] == "300",
    "large MultiIndex rowspans stay aligned"
)
for _, fixture in ipairs({ "dataframe-multiindex.html", "dataframe-styled.html" }) do
    local actual = tables.parse(table.concat(vim.fn.readfile(root .. "/tests/fixtures/" .. fixture), "\n"))[1]
    assert(#actual.rows == 3 and #actual.headers == 4, fixture .. ": " .. vim.inspect(actual))
    assert(
        actual.rows[2][1] == "east" and tonumber(actual.rows[2][4]) == 4.5,
        "real pandas MultiIndex and Styler output must parse"
    )
end
assert(
    #tables.from_bundle({ ["text/html"] = vim.NIL, ["text/plain"] = "valid fallback" }) == 0,
    "invalid HTML MIME data must leave other fallbacks available"
)
local bundle = { ["text/html"] = html, ["text/plain"] = "plaintext fallback" }
assert(tables.from_bundle(bundle) == tables.from_bundle(bundle), "unchanged HTML is parsed only once")
local doc = {
    path = "tables.ipynb",
    data = {
        metadata = {},
        cells = {
            { cell_type = "code", source = "df", outputs = { { output_type = "display_data", data = bundle } } },
        },
    },
}
local render = require "notebook.render"
local lines, spans, _, _, found = render.build(doc, {}, { max_table_rows = 1, max_table_columns = 3 })
assert(#found == 1 and found[1].cell == 1 and found[1].data == tables.from_bundle(bundle)[1])
local text = table.concat(lines, "\n")
assert(
    text:find("Showing 1/3 rows", 1, true) and not text:find("plaintext fallback", 1, true),
    "HTML tables take priority over text repr"
)
assert(spans[1].output and lines[spans[1].output + 1] == "### Output")
local expanded = render.build(doc, {}, {}, { [1] = { expanded = true } })
assert(not table.concat(expanded, "\n"):find("Showing ", 1, true))
assert(table.concat(expanded, "\n"):find("long value that must remain intact", 1, true))
bundle["text/html"] = "<b>No table</b>"
require("notebook.document").touch(doc.data.cells[1])
local fallback = render.build(doc)
assert(
    table.concat(fallback, "\n"):find("plaintext fallback", 1, true),
    "non-table HTML retains the plain-text fallback"
)
print "PASS: DataFrame tables, merged headers/indices, entities, Unicode widths, bounded previews, expansion, and MIME fallback"
