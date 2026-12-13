-- Run: nvim --headless -u NONE -i NONE -l tests/editor/options.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
vim.o.number = false
local options = require "config.options"
assert(not vim.o.number, "requiring preferences must not apply them")
local undodir = vim.fs.joinpath(vim.fn.stdpath "state", "undo")
vim.fn.mkdir(undodir, "p")
assert(vim.uv.fs_chmod(undodir, 493)) -- Simulate an existing directory with mode 0755.
options.setup()
assert(vim.fn.getfperm(undodir) == "rwx------", "existing undo directory must be private")
assert(vim.o.number and vim.bo.shiftwidth == 4)
assert(vim.o.writebackup and not vim.o.backup, "temporary write protection without permanent backups")

assert(vim.bo.swapfile, "ordinary files should retain swap recovery")
assert(vim.opt.directory:get()[1] == vim.fs.joinpath(vim.fn.stdpath "state", "swap") .. "//")

-- Stand in for FileType/EditorConfig and content-policy local overrides.
local overrides = {
    shiftwidth = 2,
    tabstop = 2,
    softtabstop = -1,
    expandtab = false,
    wrap = true,
    undofile = false,
    swapfile = false,
    synmaxcol = 0,
}
for key, value in pairs(overrides) do
    vim.opt_local[key] = value
end
vim.o.number = false
options.setup(true)
options.setup(true)
for key, value in pairs(overrides) do
    assert(vim.deep_equal(vim.opt_local[key]:get(), value), "reload discarded local " .. key)
end
assert(vim.fn.getfperm(undodir) == "rwx------", "reload must retain private undo permissions")
assert(vim.o.number, "ordinary UI defaults still refresh")
assert(vim.go.shiftwidth == 4 and vim.go.expandtab and vim.go.undofile, "global defaults remain configured")
assert(not vim.api.nvim_get_option_value("wrap", { scope = "global" }))

vim.cmd "enew"
assert(vim.bo.shiftwidth == 4 and vim.bo.expandtab, "new buffers use the configured defaults")
-- Treesitter Context must not silently replace the shared scroll margin.
vim.o.scrolloff = 5
vim.bo.filetype = "lua"
assert(require("plugins.editor.treesitter-context").opts.on_attach(api.nvim_get_current_buf()))
assert(vim.o.scrolloff == 5, "context attachment must respect the editor scroll margin")
print "PASS: explicit options setup, write backups, local override preservation, new-buffer defaults, and scroll margins"
