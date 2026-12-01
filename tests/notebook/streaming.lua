local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local terminal = require "notebook.terminal"
local function check(chunks, expected)
    local output = { text = "" }
    for _, text in ipairs(chunks) do
        terminal.append(output, text)
    end
    local lines = terminal.view(output)
    assert(table.concat(lines, "\n") == expected, vim.inspect({ chunks, lines, expected }))
    assert(output.text == table.concat(chunks), "projection must preserve original stream bytes")
    return output
end
check({ "step 0%", "\rstep 50%", "\rstep 100%\n" }, "step 100%\n")
check({ "abcdef\rXY" }, "XYcdef")
check({ "abc\bX" }, "abX")
check({ "alpha\r", "\nnext" }, "alpha\nnext")
check({ "αβ", "\bγ" }, "αγ")
check({ "abc\r\27[", "Kx" }, "x")
check({ "old\27[2K", "\rnew" }, "new")
check({ "\27]8;;https://example.org", "\27\\link\27]8;;\7" }, "link")
check({ "\27[31", "mred\27[0m plain" }, "red plain")
local output = check({ "\27[1;38;2;12;34;56mRGB\27[0m normal\n", "\27[38;5;196mred" }, "RGB normal\nred")
local lines, marks, total = terminal.view(output, 1)
assert(#lines == 1 and total == 2 and #marks == 1)
assert(marks[1].style.fg == "#0c2238" and marks[1].style.bold)
assert(marks[1].col == 0 and marks[1].finish == 3)
local saved = { text = output.text }
assert(
    vim.deep_equal({ terminal.view(saved) }, { terminal.view(output) }),
    "saved and streamed output render identically"
)
local doc = {
    path = "stream.ipynb",
    data = {
        metadata = {},
        cells = {
            { cell_type = "code", source = "print('test')", outputs = { saved } },
        },
    },
}
saved.output_type = "stream"
local render = require "notebook.render"
local projected, _, _, highlights = render.build(doc)
local buf = vim.api.nvim_get_current_buf()
render.apply(buf, projected)
render.decorate(buf, highlights)
local ns = vim.api.nvim_get_namespaces()["notebook.ansi"]
local extmarks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })
assert(#extmarks == 2 and extmarks[1][4].hl_group, "ANSI colors must become real buffer highlights")
local colored = extmarks[1][4].hl_group
vim.api.nvim_set_hl(0, colored, {})
vim.api.nvim_exec_autocmds("ColorScheme", { pattern = "notebook-test" })
assert(vim.api.nvim_get_hl(0, { name = colored }).fg == 0x0c2238, "theme changes must restore ANSI highlights")

local large = { text = ("line\n"):rep(1000) }
local limited, _, count = terminal.view(large, 5)
assert(#limited == 5 and count == 1001)
local expanded = terminal.view(large, 300)
assert(#expanded == 300, "increasing the view limit must recover retained raw output")
terminal.append(large, "last\r\27[Kdone")
local complete = terminal.view(large, 1100)
assert(complete[1001] == "done", "hidden rows keep correct control state when expanded")
print "PASS: incremental progress lines, backspaces, split escapes, UTF-8, ANSI colors, bounded views, and raw output preservation"
