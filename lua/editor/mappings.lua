-- Keep ownership across reloads; remove only bindings we still own.
local M = {}
local owners = {}

local function lookup(mode, lhs, buffer)
    -- maparg is indexed, but it only sees the current buffer and local maps
    -- shadow global ones. Inspect the requested scope directly in those cases.
    if not buffer or buffer == vim.api.nvim_get_current_buf() then
        local map = vim.fn.maparg(lhs, mode, false, true)
        if map.buffer == (buffer and 1 or 0) then
            if map.rhs == "<Nop>" then
                map.rhs = ""
            end
            return map
        end
        if buffer or not map.buffer then
            return
        end
    end
    local key = vim.keycode(lhs)
    local maps = buffer and vim.api.nvim_buf_get_keymap(buffer, mode) or vim.api.nvim_get_keymap(mode)
    for _, map in ipairs(maps) do
        if vim.keycode(map.lhs) == key then
            return map
        end
    end
end

function M.reset(owner)
    for _, entry in ipairs(owners[owner] or {}) do
        if not entry.buffer or vim.api.nvim_buf_is_valid(entry.buffer) then
            local current = lookup(entry.mode, entry.lhs, entry.buffer)
            if
                current
                and current.callback == entry.map.callback
                and current.rhs == entry.map.rhs
                and current.desc == entry.map.desc
            then
                vim.keymap.del(entry.mode, entry.lhs, entry.buffer and { buffer = entry.buffer } or {})
            end
        end
    end
    owners[owner] = {}
    return function(modes, lhs, rhs, opts)
        vim.keymap.set(modes, lhs, rhs, opts)
        local buffer = opts and opts.buffer
        if buffer == true or buffer == 0 then
            buffer = vim.api.nvim_get_current_buf()
        end
        local expanded = lhs:gsub("<leader>", function()
            return vim.g.mapleader or "\\"
        end):gsub("<localleader>", function()
            return vim.g.maplocalleader or "\\"
        end)
        for _, mode in ipairs(type(modes) == "table" and modes or { modes }) do
            -- Neovim expands `v` to both visual and select modes.
            for _, actual in ipairs(mode == "v" and { "x", "s" } or { mode }) do
                local map = lookup(actual, expanded, buffer)
                if map then
                    table.insert(owners[owner], { mode = actual, lhs = expanded, buffer = buffer, map = map })
                end
            end
        end
    end
end

return M
