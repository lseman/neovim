-- Run with the full installed plugin set:
-- nvim --headless -u ./init.lua lua/features/python/environment.lua '+luafile tests/integration/startup.lua' +qa
assert(not package.loaded["notebook.execution"], "kernel execution should load on demand")
assert(not package.loaded["features.cheatsheet.mappings"], "collect shortcuts on demand")
assert(not package.loaded["nvim-treesitter-textobjects.select"], "load selection on first text object")
local count = 0
local group = vim.api.nvim_create_augroup("StartupSmoke", { clear = true })
local first = vim.api.nvim_get_current_buf()
vim.api.nvim_create_autocmd("FileType", {
    group = group,
    buffer = first,
    callback = function()
        count = count + 1
    end,
})
vim.api.nvim_exec_autocmds("UIEnter", {})
vim.wait(100)
assert(count == 0, "FilePost must not replay FileType after the first file has loaded")
assert(vim.g.config_file_post and vim.bo.filetype == "lua")
assert(package.loaded.flash, "FilePost must load its plugins for the first file")
assert(not package.loaded.dap and vim.fn.exists ":DapContinue" == 2, "debugging should load on demand")
vim.cmd.DapToggleBreakpoint()
assert(package.loaded.dap and require("dap").configurations.python[1], "Python debugger missing")
vim.cmd.DapClearBreakpoints()
assert(not package.loaded.trouble, "Trouble should wait for first use")
vim.cmd "Trouble diagnostics open"
assert(package.loaded.trouble, "Trouble command should load the plugin")
vim.cmd "Trouble diagnostics close"
-- Vimscript is also injected into help/Markdown; stale parsers can fail only
-- during redraw, long after startup. Compile and exercise the real query here.
if pcall(vim.treesitter.language.add, "vim") then
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "tabnew", "let g:smoke = 1" })
    local tree = vim.treesitter.get_parser(buf, "vim"):parse()[1]
    local query = assert(vim.treesitter.query.get("vim", "highlights"))
    local captures = 0
    for _ in query:iter_captures(tree:root(), buf, 0, -1) do
        captures = captures + 1
    end
    assert(captures > 0, "the installed Vimscript parser and highlight query must agree")
    vim.api.nvim_buf_delete(buf, { force = true })
end
assert(#Snacks.picker.get({ source = "explorer" }) == 0, "file startup must not open the explorer")
assert(vim.api.nvim_get_current_buf() == first, "the explorer must not take focus")
assert(vim.lsp.config.clangd.offset_encoding == "utf-16")
for _, server in ipairs({ "ty", "ruff", "clangd", "rust_analyzer", "lua_ls", "biome", "vhdl_ls", "copilot" }) do
    assert(
        type(vim.lsp.config[server].cmd) == "function",
        server .. " must resolve its executable per project at launch"
    )
end
-- Function keys retain their established actions through this keymap pass.
for key, desc in pairs({
    ["<F2>"] = "Harpoon: Add file",
    ["<F3>"] = "Harpoon: Remove current",
    ["<F4>"] = "Harpoon: List",
    ["<F5>"] = "Run current cell (F5)",
    ["<F6>"] = "Run all cells (F6)",
    ["<F7>"] = "Next cell (F7)",
    ["<F8>"] = "Previous cell (F8)",
    ["<F9>"] = "Show code actions",
}) do
    assert(vim.fn.maparg(key, "n", false, true).desc == desc, key .. " changed")
end
for _, key in ipairs({ "<F10>", "<F11>", "<F12>" }) do
    assert(vim.fn.maparg(key, "n") == "", key .. " must stay unassigned")
end
local sessions, buffers = require "editor.sessions", require "editor.buffers.tabs"
vim.o.number = false
vim.cmd.Reload()
assert(vim.o.number, "reload reapplies preferences")
assert(
    require "editor.sessions" == sessions and require "editor.buffers.tabs" == buffers,
    "reload preserves live module state"
)
local after = #vim.api.nvim_get_autocmds({})
vim.cmd.Reload()
assert(#vim.api.nvim_get_autocmds({}) == after, "repeated reload does not duplicate callbacks")
for _, command in ipairs({ "SessionLoad", "SessionSave", "RootInfo", "FormatInfo", "KeymapsExport", "ConfigHealth" }) do
    assert(vim.fn.exists(":" .. command) == 2, "missing command: " .. command)
end
assert(vim.fn.exists "#FileExplorer#BufEnter" == 0, "netrw must not claim directory buffers")
local directory = vim.fn.getcwd()
vim.cmd.edit(vim.fn.fnameescape(directory))
assert(vim.bo.filetype == "oil", "directories open in Oil, got " .. vim.bo.filetype)
vim.cmd.bwipeout()
assert(not require("lazy.core.config").plugins.neotest)
assert(vim.fn.maparg(" tn", "n") == "<Cmd>tabnew<CR>")
-- Exercise the first surround shortcut through Lazy's real key loader.
assert(not package.loaded["mini.surround"], "surround should load on first use")
local flash_jump = vim.fn.maparg("s", "n", false, true)
vim.cmd "enew"
vim.bo.buftype = "nofile"
vim.bo.bufhidden = "hide"
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "word" })
local function keys(input)
    vim.api.nvim_feedkeys(vim.keycode(input), "xt", false)
end
keys 'gsaiw"'
assert(vim.api.nvim_get_current_line() == '"word"', "first-use surround adds quotes")
keys [[gsr"']]
assert(vim.api.nvim_get_current_line() == "'word'", "surround replaces quotes")
keys "gsd'"
assert(vim.api.nvim_get_current_line() == "word", "surround deletes quotes")
keys "viwgsa)"
assert(vim.api.nvim_get_current_line() == "(word)", "surround wraps a visual selection")
assert(vim.deep_equal(flash_jump, vim.fn.maparg("s", "n", false, true)), "surround preserves Flash")
vim.bo.modified = false
vim.cmd.buffer(first)
vim.api.nvim_del_augroup_by_id(group)
print "PASS: real startup/reload, FilePost loading, native LSP overrides, commands, and preserved state"

-- Lazy replays FileType when the Markdown renderer first loads.
vim.cmd.edit "README.md"
assert(vim.v.errmsg == "", vim.v.errmsg)
for _, key in ipairs({ "[[", "]]" }) do
    assert(vim.fn.maparg(key, "n", false, true).buffer == 1, "missing Markdown heading motion " .. key)
end
vim.bo.filetype = "text"
assert(vim.v.errmsg == "", vim.v.errmsg)
for _, key in ipairs({ "[[", "]]" }) do
    assert(vim.fn.maparg(key, "n", false, true).buffer ~= 1, "stale Markdown heading motion " .. key)
end
print "PASS: Markdown heading mappings load and clean up without errors"
