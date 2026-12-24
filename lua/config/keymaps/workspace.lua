local M = {}

function M.setup(map)
    local buffers = require "editor.buffers.tabs"
    local default_opts = { noremap = true, silent = true }

    map("n", "<leader>Ss", function()
        require("editor.sessions").save({ explicit = true })
    end, { desc = "Save workspace" })
    map("n", "<leader>Sl", function()
        require("editor.sessions").load()
    end, { desc = "Restore workspace" })
    map("n", "<leader>Sf", function()
        require("editor.sessions").select()
    end, { desc = "Select saved workspace" })
    map("n", "<leader>SL", function()
        require("editor.sessions").load({ last = true })
    end, { desc = "Restore last workspace" })
    map("n", "<leader>Sx", function()
        require("editor.sessions").stop()
    end, { desc = "Disable session autosave" })

    map("n", "<leader>jh", "<cmd>TaskHistory<CR>", { desc = "Recent project tasks" })
    map("n", "<leader>jp", "<cmd>TaskPick<CR>", { desc = "Select project task" })
    map("n", "<leader>jt", "<cmd>Task<CR>", { desc = "Run project task" })
    map("n", "<leader>jr", "<cmd>TaskRepeat<CR>", { desc = "Repeat project task" })
    map("n", "<leader>jx", "<cmd>TaskStop<CR>", { desc = "Cancel project task" })
    map("n", "<leader>jq", "<cmd>TaskOutput<CR>", { desc = "Task / quickfix output" })

    -- ── Buffers & Tabs ──────────────────────────────────────────────────

    map("n", "<C-]>", function()
        buffers.cycle(1)
    end, default_opts)
    map("n", "<A-[>", function()
        buffers.cycle(-1)
    end, default_opts)

    -- Buffer 1–9
    for i = 1, 9 do
        map("n", "<C-" .. i .. ">", function()
            buffers.go(i)
        end, {
            noremap = true,
            silent = true,
            desc = "Buffer " .. i,
        })
    end

    map("n", "<leader>tn", "<cmd>tabnew<CR>", { desc = "New tab", silent = true })
    map("n", "<leader>tc", "<cmd>tabclose<CR>", { desc = "Close tab", silent = true })
    map("n", "<leader>to", "<cmd>tabonly<CR>", { desc = "Close other tabs", silent = true })

    map("n", "<leader>th", "<cmd>tabprevious<CR>", { desc = "Previous tab", silent = true })
    map("n", "<leader>tl", "<cmd>tabnext<CR>", { desc = "Next tab", silent = true })
    map("n", "<leader>bn", "<cmd>enew<CR>", { desc = "New buffer", silent = true })
    map("n", "<leader>bh", function()
        buffers.cycle(-1)
    end, { desc = "Previous buffer" })
    map("n", "<leader>bl", function()
        buffers.cycle(1)
    end, { desc = "Next buffer" })

    -- ── Buffer Navigation ────────────────────────────────────────────────

    map("n", "<Tab>", function()
        buffers.cycle(1)
    end, { desc = "Next buffer" })
    map("n", "<S-Tab>", function()
        buffers.cycle(-1)
    end, { desc = "Previous buffer" })
    map("n", "<leader>bd", function()
        buffers.close()
    end, { desc = "Close buffer" })
    map("n", "<leader>bD", buffers.close_others, { desc = "Close other buffers in tab" })

    map("n", "]d", function()
        vim.diagnostic.jump({
            count = vim.v.count1,
            on_jump = function(_, buf)
                vim.diagnostic.open_float({ bufnr = buf, scope = "cursor", focus = false })
            end,
        })
    end, { desc = "Next diagnostic" })
    map("n", "[d", function()
        vim.diagnostic.jump({
            count = -vim.v.count1,
            on_jump = function(_, buf)
                vim.diagnostic.open_float({ bufnr = buf, scope = "cursor", focus = false })
            end,
        })
    end, { desc = "Previous diagnostic" })
    map("n", "<leader>dl", vim.diagnostic.open_float, { desc = "Line diagnostics" })
end

return M
