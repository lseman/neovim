local api = vim.api
local mode_order = { "n", "i", "v", "x", "o", "t", "c" }

-- Excluded first-words (noise mappings we don't want in the cheatsheet)
local excluded_words = {
    "<Plug>",
    "nvim",
    "lua",
    "vim", -- includes "Vim.snippet.jump" etc.
    "plugin",
    "toggle",
    "default", -- default Neovim help entries
}

local function capitalize(str)
    return (str:gsub("^%l", string.upper))
end

local function is_excluded(word)
    local w = word:lower()
    for _, ex in ipairs(excluded_words) do
        if w == ex:lower() or w:find(ex:lower() .. "%.") then
            return true
        end
    end
    return false
end

--- Collect and group all keymaps.
--- Returns { category = { { desc, key }, ... } }
return function(bufnr)
    local groups = {}
    local seen = {}

    local function add_maps(maps)
        for _, map in ipairs(maps) do
            local lhs = map.lhs or ""
            local desc = map.desc or ""
            local mode = map.mode or "n"

            -- Skip empty, multi-line, or single-char descriptions
            if desc == "" then
                goto continue
            end
            if desc:find "\n" then
                goto continue
            end
            local word_count = select(2, desc:gsub("%S+", ""))
            if word_count < 1 then
                goto continue
            end

            -- Skip default Neovim help mappings (desc contains "-default")
            if desc:match "%-default$" then
                goto continue
            end

            -- Extract first word as category
            local category = desc:match "%S+"
            if is_excluded(category) then
                goto continue
            end
            category = capitalize(category)

            -- Skip mode-only entries for non-normal modes (avoids noise from which-key etc.)
            if mode ~= "n" and map.rhs == nil and not map.callback then
                goto continue
            end

            -- Build a unique key to deduplicate
            local display_key = lhs:gsub("^ ", "<leader> +")
            local uniq = category .. "\0" .. display_key .. "\0" .. desc
            if seen[uniq] then
                goto continue
            end
            seen[uniq] = true

            -- Remove first word from description for the card body
            local action = desc:match "%s(.+)" or desc
            action = capitalize(action)

            if not groups[category] then
                groups[category] = {}
            end
            table.insert(groups[category], { action, display_key })

            ::continue::
        end
    end

    for _, mode in ipairs(mode_order) do
        add_maps(api.nvim_get_keymap(mode))
        if api.nvim_buf_is_valid(bufnr or 0) then
            add_maps(api.nvim_buf_get_keymap(bufnr or 0, mode))
        end
    end

    -- Remove groups with only one entry (usually noise)
    for cat, mappings in pairs(groups) do
        if #mappings <= 1 then
            groups[cat] = nil
        end
    end

    return groups
end
