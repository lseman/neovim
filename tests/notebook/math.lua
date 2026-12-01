local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local math = require "notebook.math"
local expressions = {
    "$inline$",
    "$$x^2$$",
    "```python",
    "$$not math$$",
    "```",
    "$$",
    "\\frac{a}{b}",
    "$$",
    "\\[",
    "\\begin{pmatrix}1&2\\\\3&4\\end{pmatrix}",
    "\\]",
    "$$unclosed",
}
local found = math.find(expressions)
assert(#found == 3 and found[1].row == 2 and found[2].row == 6 and found[2].end_row == 8)
assert(
    found[3].row == 9 and found[3].end_row == 11,
    "recognize bracket math and ignore inline, fenced, and incomplete math"
)
local doc = {
    path = "math.ipynb",
    data = {
        metadata = {},
        cells = {
            {
                cell_type = "code",
                source = "display(eq)",
                outputs = {
                    { output_type = "display_data", data = { ["text/latex"] = "$x^2$" } },
                },
            },
        },
    },
}
local _, _, placements = require("notebook.render").build(doc)
assert(#placements == 1 and placements[1].math:find("x^2", 1, true), "LaTeX MIME outputs become display equations")
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/snacks.nvim")
require("snacks").setup({ image = { enabled = true, math = { enabled = false } } })
if not math.available() then
    print "PASS: display math discovery, MIME math, code fences, and text fallback (conversion tools unavailable)"
    return
end
local terminal = require "snacks.image.terminal"
terminal.detect = function(callback)
    if callback then
        callback({ terminal = "ghostty", version = "test" })
    end
end
terminal.env = function()
    return { name = "ghostty", supported = true, placeholders = true }
end
terminal.request = function() end
local api = vim.api
local buf = api.nvim_get_current_buf()
api.nvim_buf_set_lines(buf, 0, -1, false, expressions)
local src = assert(math.source(buf, found[2].math))
assert(src == math.source(buf, found[2].math), "identical equations must reuse their cached TeX source")
assert(table.concat(vim.fn.readfile(src), "\n"):find("\\frac{a}{b}", 1, true))
local image = Snacks.image.image.new(src)
assert(
    vim.wait(45000, function()
        return image:ready() or image:failed()
    end, 20),
    "equation conversion must finish"
)
assert(image:ready(), "real LaTeX conversion failed: " .. vim.inspect(image._convert))
local images = require "notebook.images"
images.prepare(buf, {})
images.update(buf, { found[2] })
local ns = require("snacks.image.placement").ns
assert(
    vim.wait(5000, function()
        for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
            if mark[4].virt_text or mark[4].virt_lines then
                return true
            end
        end
        return false
    end, 20),
    "a converted equation must create an image grid"
)
images.clear(buf)
images.prepare(buf, { math = false })
images.update(buf, found)
assert(#api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}) == 0, "math=false leaves equations as text")
images.clear(buf)
local old_color = api.nvim_get_hl(0, { name = "SnacksImageMath" })
api.nvim_set_hl(0, "SnacksImageMath", { fg = "#123456" })
assert(src ~= math.source(buf, found[2].math), "theme colors must be part of the equation cache key")
api.nvim_set_hl(0, "SnacksImageMath", old_color)
print "PASS: display math discovery, MIME math, cached TeX, real equation conversion, and inline equation placement"
