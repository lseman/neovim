-- Interactive reference built from live editor mappings.
-- Terminal card-grid cheatsheet — groups mappings by first word of desc,
-- displays them in columns.
-- Inspired by NvChad's grid.lua but self-contained and config-agnostic.

local M = {}
local api = vim.api

-- ── Highlight groups ──────────────────────────────────────────────────────

local function setup_hl()
    local function hex(name)
        local h = api.nvim_get_hl(0, { name = name, link = false })
        return h and h.fg or 0xffffff
    end

    api.nvim_set_hl(0, "CheatsheetTitle", {
        fg = hex "Identifier",
        bold = true,
    })
    api.nvim_set_hl(0, "CheatsheetCard", {
        link = "Comment",
    })
    api.nvim_set_hl(0, "CheatsheetKey", {
        fg = hex "String",
        bold = true,
    })
    api.nvim_set_hl(0, "CheatsheetAction", {
        link = "Normal",
    })
end

function M.collect_mappings(bufnr)
    return require "features.cheatsheet.mappings"(bufnr)
end

-- ── Rendering ────────────────────────────────────────────────────────────

M.open = function()
    local source_buf = api.nvim_get_current_buf()
    setup_hl()

    local buf = api.nvim_create_buf(false, true)
    local win = api.nvim_open_win(buf, true, {
        relative = "editor",
        width = math.max(1, vim.o.columns - 4),
        height = math.max(1, vim.o.lines - 6),
        row = 2,
        col = 2,
        style = "minimal",
        border = require("config.ui").border,
    })

    vim.wo[win].wrap = false
    vim.wo[win].cursorline = false
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = "no"
    vim.wo[win].foldenable = false

    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].modifiable = false
    vim.bo[buf].filetype = "cheatsheet"

    -- Close keymaps
    vim.keymap.set("n", "q", "<cmd>close<CR>", { buffer = buf, silent = true, noremap = true })
    vim.keymap.set("n", "<Esc>", "<cmd>close<CR>", { buffer = buf, silent = true, noremap = true })

    M.render(buf, win, source_buf)

    -- Redraw on resize
    local group = api.nvim_create_augroup("CheatsheetResize" .. buf, { clear = true })
    api.nvim_create_autocmd({ "WinResized", "VimResized" }, {
        group = group,
        callback = function()
            if not api.nvim_win_is_valid(win) or not api.nvim_buf_is_valid(buf) then
                return
            end
            api.nvim_win_set_config(win, {
                width = math.max(1, vim.o.columns - 4),
                height = math.max(1, vim.o.lines - 6),
            })
            M.render(buf, win, source_buf)
        end,
    })
    api.nvim_create_autocmd("BufWipeout", {
        group = group,
        buffer = buf,
        once = true,
        callback = function()
            api.nvim_del_augroup_by_id(group)
        end,
    })
end

local function set_lines(buf, lines)
    vim.bo[buf].modifiable = true
    local ok, err = pcall(api.nvim_buf_set_lines, buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    if not ok then
        error(err)
    end
end

M.render = function(buf, win, source_buf)
    if not api.nvim_buf_is_valid(buf) or not api.nvim_win_is_valid(win) then
        return
    end
    local ns = api.nvim_create_namespace "cheatsheet"
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)

    local groups = M.collect_mappings(source_buf)

    -- Sort category names
    local categories = vim.tbl_keys(groups)
    table.sort(categories)

    if #categories == 0 then
        set_lines(buf, { "No mappings found." })
        return
    end

    -- Use editor dimensions as fallback when window is too small
    local win_w = api.nvim_win_get_width(win or 0)
    if win_w < 40 then
        win_w = vim.o.columns - 8
    end

    -- Calculate card width from the longest key+action pair
    local max_card_w = 0
    for _, cat in ipairs(categories) do
        max_card_w = math.max(max_card_w, api.nvim_strwidth(cat) + 2)
        for _, mapping in ipairs(groups[cat]) do
            local w = api.nvim_strwidth(mapping[1]) + api.nvim_strwidth(mapping[2]) + 8
            max_card_w = math.max(max_card_w, w)
        end
    end

    -- Determine columns: each card gets max_card_w + padding
    local padding = require("config.ui").spacing.cheatsheet
    local usable_w = win_w - 8 -- border padding
    local cols_qty = math.floor(usable_w / (max_card_w + padding))
    if cols_qty < 1 then
        cols_qty = 1
    end

    local card_slot_w = max_card_w

    -- Distribute cards into columns
    local card_rows_per_col = {}
    for c = 1, cols_qty do
        card_rows_per_col[c] = {}
    end

    local card_idx = 0
    for _, cat in ipairs(categories) do
        card_idx = card_idx + 1
        local col = ((card_idx - 1) % cols_qty) + 1

        -- Category header
        local header_str = " " .. cat .. " "
        local header_w = api.nvim_strwidth(header_str)
        local pad_l = math.floor((max_card_w - header_w) / 2)
        table.insert(card_rows_per_col[col], {
            { string.rep(" ", pad_l), "CheatsheetCard" },
            { header_str, "CheatsheetTitle" },
            { string.rep(" ", max_card_w - pad_l - header_w), "CheatsheetCard" },
        })

        -- Mapping rows
        for _, mapping in ipairs(groups[cat]) do
            local key = mapping[2]
            local action = mapping[1]
            local content = "  "
                .. key
                .. string.rep(" ", max_card_w - api.nvim_strwidth(key) - api.nvim_strwidth(action) - 4)
                .. action
                .. "   "
            table.insert(card_rows_per_col[col], {
                { content, "CheatsheetCard" },
            })
        end

        -- Separator line
        table.insert(card_rows_per_col[col], {
            { string.rep("─", max_card_w), "CheatsheetCard" },
        })
    end

    -- Find max rows across all columns
    local max_rows = 0
    for c = 1, cols_qty do
        max_rows = math.max(max_rows, #card_rows_per_col[c])
    end

    -- Allocate one buffer line per card row
    local total_rows = max_rows
    local empty_lines = {}
    for _ = 1, total_rows do
        table.insert(empty_lines, "")
    end
    set_lines(buf, empty_lines)

    -- Draw extmarks for each column
    for c = 1, cols_qty do
        local col_start_col = (c - 1) * (card_slot_w + padding) + 2 -- +2 for border
        if col_start_col >= win_w then
            break
        end

        for r = 1, #card_rows_per_col[c] do
            local row = r - 1
            api.nvim_buf_set_extmark(buf, ns, row, 0, {
                virt_text_win_col = col_start_col,
                virt_text = card_rows_per_col[c][r],
                virt_text_pos = "overlay",
            })
        end
    end

    -- Fill remaining space with empty lines for columns that have fewer rows
    for c = 1, cols_qty do
        local col_start_col = (c - 1) * (card_slot_w + padding) + 2
        if col_start_col >= win_w then
            break
        end
        for r = #card_rows_per_col[c] + 1, max_rows do
            api.nvim_buf_set_extmark(buf, ns, r - 1, 0, {
                virt_text_win_col = col_start_col,
                virt_text = { { string.rep(" ", card_slot_w), "CheatsheetCard" } },
                virt_text_pos = "overlay",
            })
        end
    end

    -- Fill empty lines below all columns
    for r = max_rows + 1, total_rows do
        api.nvim_buf_set_extmark(buf, ns, r - 1, 0, {
            virt_text = { { string.rep(" ", win_w), "CheatsheetCard" } },
            virt_text_pos = "overlay",
        })
    end
end

-- ── User command ────────────────────────────────────────────────────────

function M.setup()
    vim.api.nvim_create_user_command("Cheatsheet", function()
        M.open()
    end, {
        desc = "Open keymap cheatsheet",
    })
end

return M
