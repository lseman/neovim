local M = {}

function M.setup(map)
    local buffers = require "editor.tab_buffers"
    local default_opts = { noremap = true, silent = true }

    map("n", "<leader>ss", function()
        require("editor.sessions").load()
    end, { desc = "Restore workspace" })
    map("n", "<leader>sS", function()
        require("editor.sessions").select()
    end, { desc = "Select saved workspace" })
    map("n", "<leader>sL", function()
        require("editor.sessions").load({ last = true })
    end, { desc = "Restore last workspace" })
    map("n", "<leader>sX", function()
        require("editor.sessions").stop()
    end, { desc = "Disable session autosave" })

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
    map("n", "<leader>tc", "<cmd>tabclose<CR>", default_opts)
    map("n", "<leader>to", "<cmd>tabonly<CR>", default_opts)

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
        vim.diagnostic.jump({ count = vim.v.count1, float = true })
    end, { desc = "Next diagnostic" })
    map("n", "[d", function()
        vim.diagnostic.jump({ count = -vim.v.count1, float = true })
    end, { desc = "Previous diagnostic" })
    map("n", "<leader>dl", vim.diagnostic.open_float, { desc = "Line diagnostics" })
end

return M
