-- Exercise real conversion, terminal image requests, and inline placeholder grids.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
require("config.compat").setup()
vim.deprecate = function(name)
    error("unexpected deprecated call during image rendering: " .. name)
end
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/snacks.nvim")
if vim.fn.executable "magick" == 0 and vim.fn.executable "convert" == 0 then
    print "SKIP: image conversion test needs ImageMagick"
    return
end
require("snacks").setup({ image = { enabled = true, math = { enabled = false } } })
local terminal = require "snacks.image.terminal"
local requests = {}
-- Emulate only the terminal; use actual Snacks conversion and placements.
terminal.detect = function(callback)
    if callback then
        callback({ terminal = "ghostty", version = "test" })
    end
end
terminal.env = function()
    return { name = "ghostty", supported = true, placeholders = true }
end
terminal.request = function(request)
    requests[#requests + 1] = vim.deepcopy(request)
end
local images = require "notebook.images"
local api = vim.api
local buf = api.nvim_get_current_buf()
local source = root .. "/tests/fixtures/notebook.png"
api.nvim_buf_set_lines(buf, 0, -1, false, { "Image output", "![Notebook image](<" .. source .. ">)", "after image" })
images.prepare(buf, {})
local function update(row)
    images.update(
        buf,
        { { src = source, row = row, col = 0, finish = #api.nvim_buf_get_lines(buf, row - 1, row, false)[1] } }
    )
end
local original_new = require("snacks.image.placement").new
local updates = 0
require("snacks.image.placement").new = function(...)
    local placement = original_new(...)
    local original_update = placement.update
    placement.update = function(...)
        updates = updates + 1
        return original_update(...)
    end
    return placement
end
update(2)
local placement_module = require "snacks.image.placement"
local ns = placement_module.ns
local function grid()
    for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
        if mark[4].virt_lines or mark[4].virt_text then
            return true
        end
    end
    return false
end
assert(vim.wait(10000, grid, 20), "real image placement must produce a visible placeholder grid")
assert(images.info(buf):find("inline", 1, true))
local transfer, placement = false, false
for _, request in ipairs(requests) do
    transfer = transfer or (request.f == 100 and request.data ~= nil)
    placement = placement or request.a == "p"
end
assert(transfer and placement, "renderer must both transmit the PNG and place it in the terminal")
vim.wait(100)
local stable_updates = updates
update(2)
for _ = 1, 5 do
    api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
end
vim.wait(50)
assert(updates == stable_updates, "unchanged entries and cursor movement must not update image placements")
local stable_id = api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})[1][1]
local before_requests = #requests
local changed_header = api.nvim_buf_get_lines(buf, 0, -1, false)
changed_header[1] = "Image output · execution #2"
require("notebook.render").apply(buf, changed_header)
update(2)
vim.wait(50)
assert(api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})[1][1] == stable_id, "status changes keep the same image anchor")
for index = before_requests + 1, #requests do
    assert(requests[index].a ~= "d", "ordinary status changes must not delete an image placement")
end
-- Finishing execution repaints the whole notebook, often without moving images.
local projection = api.nvim_buf_get_lines(buf, 0, -1, false)
for _ = 1, 3 do
    api.nvim_buf_set_lines(buf, 0, -1, false, projection)
    update(2)
    assert(vim.wait(1000, grid, 20), "images must survive complete same-position redraws")
end
vim.wait(300)
assert(grid(), "the image must remain after deferred updates settle")
api.nvim_buf_set_lines(buf, 0, 0, false, { "new line" })
update(3)
assert(
    vim.wait(1000, function()
        for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})) do
            if mark[2] >= 2 then
                return true
            end
        end
        return false
    end),
    "placements follow notebook layout changes"
)
images.update(buf, {})
assert(vim.wait(1000, function()
    return #api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}) == 0
end))
images.clear(buf)
placement_module.new = original_new
print "PASS: real PNG conversion, Kitty image transfer, inline grids, position updates, and cleared-output cleanup"
