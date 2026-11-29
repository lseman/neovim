-- Run: nvim --headless -u NONE -i NONE -l tests/theme-picker/picker.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(root .. "/local/theme-picker")
local api = vim.api
-- Exercise real persistence without touching the user's saved theme.
local original_stdpath = vim.fn.stdpath
local test_data = vim.fn.tempname()
vim.fn.mkdir(test_data, "p")
vim.fn.stdpath = function(kind)
    return kind == "data" and test_data or original_stdpath(kind)
end
local picker = require "theme_picker"
require "theme_picker.state"
vim.fn.stdpath = original_stdpath
local readfile = vim.fn.readfile
vim.fn.readfile = function()
    return { "github-dark", "invalid-background" }
end
picker.setup()
assert(vim.g.current_theme == "github-dark", "startup restores saved theme")
vim.fn.readfile = function()
    return { "nonexistent-theme", "dark" }
end
picker.setup()
assert(vim.g.current_theme == "habamax", "missing saved/default themes use native fallback")
vim.fn.readfile = readfile
vim.g.current_theme = nil
assert(not package.loaded["theme_picker.picker"], "picker UI stays unloaded at startup")
vim.cmd.colorscheme "github-dark"
assert(vim.g.colors_name == "github-dark", "local colorscheme is discoverable")
local origin = api.nvim_get_current_win()
local original_completion = vim.fn.getcompletion
vim.fn.getcompletion = function(_, kind)
    assert(kind == "color")
    return { "desert", "evening", "slate" }
end
vim.cmd.colorscheme "slate"
local background = vim.o.background
local function windows()
    local input = api.nvim_get_current_win()
    for _, win in ipairs(api.nvim_list_wins()) do
        if win ~= input and win ~= origin then
            return input, win
        end
    end
    error "Missing preview window"
end
local function key(buf, mode, lhs)
    for _, map in ipairs(api.nvim_buf_get_keymap(buf, mode)) do
        if map.lhs == lhs then
            return map.callback()
        end
    end
    error("Missing key " .. lhs)
end
picker.open()
local input, preview = windows()
local input_buf, preview_buf = api.nvim_win_get_buf(input), api.nvim_win_get_buf(preview)
assert(api.nvim_buf_line_count(preview_buf) == 3)
assert(api.nvim_win_get_cursor(preview)[1] == 3, "actual active theme selected")
assert(api.nvim_win_get_cursor(input)[1] == 1, "input cursor stays on one line")
assert(not vim.bo[preview_buf].modifiable)
assert(vim.g.colors_name == "slate" and vim.o.background == background, "preview restores current theme")
local ns = api.nvim_create_namespace "ThemePicker"
assert(#api.nvim_buf_get_extmarks(preview_buf, ns, 0, -1, {}) == 3)
picker.open()
assert(#api.nvim_list_wins() == 3, "repeated open does not leak windows")
local function filter(text)
    api.nvim_buf_set_lines(input_buf, 0, -1, false, { text })
    api.nvim_exec_autocmds("TextChangedI", { buffer = input_buf })
end
filter "des"
assert(api.nvim_buf_line_count(preview_buf) == 1)
filter "["
assert(api.nvim_buf_get_lines(preview_buf, 0, 1, false)[1]:find("No matching themes", 1, true))
assert(#api.nvim_buf_get_extmarks(preview_buf, ns, 0, -1, {}) == 0, "no stale preview marks")
key(input_buf, "i", "<CR>")
assert(api.nvim_win_is_valid(input), "empty selection is harmless")
filter ""
key(input_buf, "i", "<Down>")
assert(api.nvim_win_get_cursor(preview)[1] == 2)
assert(api.nvim_win_get_cursor(input)[1] == 1)
key(input_buf, "i", "<CR>")
assert(vim.g.colors_name == "evening", "selected theme applied")
assert(vim.fn.readfile(test_data .. "/theme_picker_last.txt")[1] == "evening", "selected theme is persisted")
assert(#api.nvim_list_wins() == 1 and not api.nvim_buf_is_valid(input_buf))
picker.close()
picker.toggle()
input, preview = windows()
api.nvim_set_current_win(preview)
assert(api.nvim_win_is_valid(input), "switching within picker keeps it open")
api.nvim_set_current_win(origin)
assert(#api.nvim_list_wins() == 1, "leaving picker closes both windows")
picker.open()
input, preview = windows()
api.nvim_win_close(input, true)
assert(#api.nvim_list_wins() == 1, "closing search window also closes preview")
vim.fn.getcompletion = original_completion
picker.open()
input, preview = windows()
assert(api.nvim_buf_line_count(api.nvim_win_get_buf(preview)) > 1, "real colorscheme discovery works")
picker.toggle()
assert(#api.nvim_list_wins() == 1)
vim.fn.delete(test_data, "rf")
print "PASS: discovery, previews, active theme, literal filtering, navigation, selection, close/reopen, window cleanup"
