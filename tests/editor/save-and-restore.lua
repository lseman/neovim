-- Run: nvim --headless -u NONE -i NONE -l tests/editor/save-and-restore.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
vim.cmd "filetype on"
vim.o.hidden = true
-- Stand in for the position ShaDa restores from an earlier session. Registered
-- first, so it runs before the configuration reads the mark.
local remembered
api.nvim_create_autocmd("BufReadPost", {
    callback = function(args)
        if remembered then
            api.nvim_buf_set_mark(args.buf, '"', remembered, 0, {})
        end
    end,
})
require("config.autocmds").setup()
local temp = vim.fn.tempname()
vim.fn.mkdir(temp, "p")
local function file(name, lines)
    local path = temp .. "/" .. name
    vim.fn.writefile(lines, path)
    return path
end

-- Saving trims ordinary code, but never content where trailing space matters.
local function saved(name, setup)
    vim.cmd.edit(file(name, { "keep" }))
    if setup then
        setup(api.nvim_get_current_buf())
    end
    api.nvim_buf_set_lines(0, 0, -1, false, { " context  ", "next" })
    vim.cmd "silent write"
    local line = vim.fn.readfile(api.nvim_buf_get_name(0))[1]
    vim.cmd "bwipeout!"
    return line
end
assert(saved "code.lua" == " context", "code is trimmed")
for _, name in ipairs({ "change.diff", "change.patch", "notes.md", "notes.qmd" }) do
    assert(saved(name) == " context  ", name .. " must keep trailing whitespace")
end
for _, ft in ipairs({ "gitsendemail", "mail", "sql" }) do
    local line = saved(ft .. ".txt", function()
        vim.bo.filetype = ft
    end)
    assert(line == " context  ", ft .. " must keep trailing whitespace")
end
vim.g.disable_autoformat = true
assert(saved "global.lua" == " context  ", "the global format toggle covers trimming")
vim.g.disable_autoformat = false
local line = saved("buffer.lua", function(buf)
    vim.b[buf].disable_autoformat = true
end)
assert(line == " context  ", "the buffer format toggle covers trimming")
vim.fn.mkdir(temp .. "/node_modules", "p")
assert(saved "node_modules/vendor.lua" == " context  ", "vendored files are left alone")
vim.fn.mkdir(temp .. "/styled", "p")
file("styled/.editorconfig", { "root = true", "[*]", "trim_trailing_whitespace = false" })
vim.cmd "runtime plugin/editorconfig.lua"
assert(saved "styled/code.lua" == " context  ", "editorconfig can opt out of trimming")

-- Reading a file restores its last position, except for messages that start afresh.
remembered = 3
local function opened(name)
    vim.cmd.edit(file(name, { "one", "two", "three" }))
    local row = api.nvim_win_get_cursor(0)[1]
    vim.cmd "bwipeout!"
    return row
end
assert(opened "restore.lua" == 3, "the last position is restored")
for _, name in ipairs({ "COMMIT_EDITMSG", "git-rebase-todo" }) do
    assert(opened(name) == 1, name .. " must open at the top")
end
vim.cmd.edit(file("front.lua", { "a", "b", "c", "d" }))
api.nvim_win_set_cursor(0, { 1, 0 })
local background = vim.fn.bufadd(file("background.lua", { "one", "two", "three" }))
vim.fn.bufload(background)
assert(api.nvim_win_get_cursor(0)[1] == 1, "a background load must not move the current cursor")
api.nvim_set_current_buf(background)
assert(api.nvim_win_get_cursor(0)[1] == 3, "a background buffer restores once it is displayed")
remembered = nil

-- History is long, and OSC52 replaces the system clipboard only over SSH.
local function options(ssh)
    vim.g.clipboard = nil
    vim.env.SSH_TTY, vim.env.SSH_CONNECTION = ssh, nil
    package.loaded["config.options"] = nil
    require("config.options").setup()
    return vim.g.clipboard
end
assert(options(nil) == nil, "a local session uses Neovim's system clipboard provider")
assert(options("/dev/pts/9").name == "OSC52", "SSH sessions copy through the terminal")
assert(vim.o.history == 10000)

vim.fn.delete(temp, "rf")
print "PASS: guarded whitespace trimming, cursor restore, history size, and SSH-only OSC52"
