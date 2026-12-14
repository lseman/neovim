-- Some Neovim runtimes register heading cleanup in both markdown.vim and
-- markdown.lua. Lazy replays FileType, so the second unmap raises E31.
local undo = vim.b.undo_ftplugin or ""
for _, key in ipairs({ "[[", "]]" }) do
    local unmap = "nunmap <buffer> " .. key
    local first, last = undo:find("|sil! " .. unmap .. "|", 1, true)
    if first and undo:find('exe "' .. unmap .. '"', last, true) then
        undo = undo:sub(1, first - 1) .. undo:sub(last)
    end
end
vim.b.undo_ftplugin = undo
