-- Run: nvim --headless -u NONE -i NONE -l tests/benchmarks/notebook.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local output = require "notebook.output"
local render = require "notebook.render"
local temp = vim.fn.tempname()
local png = assert(io.open(root .. "/tests/fixtures/notebook.png", "rb"))
local image = vim.base64.encode(png:read "*a")
png:close()
local doc = { path = "benchmark.ipynb", data = { metadata = {}, cells = {} } }
for i = 1, 1000 do
    doc.data.cells[i] = i % 5 == 0
            and {
                cell_type = "markdown",
                source = ("# Section %d\n\nText with **emphasis** and $x^2$.\n"):format(i):rep(10),
            }
        or {
            cell_type = "code",
            source = ("print('cell %d')\n"):format(i):rep(20),
            outputs = {
                { output_type = "stream", name = "stdout", text = ("line %d\n"):format(i):rep(50) },
                { output_type = "display_data", data = { ["image/png"] = image } },
            },
        }
end
local options = { cache = temp }
local function measure(label, invalidate, change, buffer)
    local samples = {}
    for i = 1, 20 do
        if invalidate then
            render.invalidate(doc)
        end
        if change then
            output.apply(doc, 501, "stream", { name = "stdout", text = "update " .. i .. "\r" })
        end
        collectgarbage "collect"
        local started = vim.uv.hrtime()
        local lines = render.build(doc, { [501] = "running " .. i }, options)
        if buffer then
            render.apply(buffer, lines)
        end
        samples[i] = (vim.uv.hrtime() - started) / 1e6
    end
    table.sort(samples)
    print(("%s: median %.2f ms; p95 %.2f ms"):format(label, samples[10], samples[19]))
    return samples[10]
end
local cold = measure("Full body rebuild", true)
local cached = measure("Cached status refresh", false)
measure("One changed cell", false, true)
local buffer = vim.api.nvim_get_current_buf()
render.apply(buffer, render.build(doc, {}, options))
measure("Cached refresh plus buffer patch", false, true, buffer)
print(
    ("1000 cells; %.1fx faster cached projection; assembly included, buffer diff/terminal excluded"):format(
        cold / cached
    )
)
vim.fn.delete(temp, "rf")
