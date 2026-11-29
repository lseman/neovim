-- Invoked by theme-palettes.lua in a fresh Neovim process.
local request = vim.json.decode(table.concat(vim.fn.readfile(arg[1]), "\n"))
vim.opt.rtp = request.paths
vim.o.background = request.background
local palettes = require "theme_picker.palette"
palettes.prepare(request.names, {}, function() end)
assert(not palettes.is_pending(), "a fresh editor must read the disk cache without starting a sampler")
assert(palettes.get(request.names[1]).bg == request.expected)
print "PASS: fresh-process palette cache"
