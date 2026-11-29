local M = {}

function M.setup()
    local api = vim.api
    local group = api.nvim_create_augroup("EditorConveniences", { clear = true })
    api.nvim_create_autocmd("BufWritePre", {
        group = group,
        callback = function(args)
            local name = api.nvim_buf_get_name(args.buf)
            if vim.bo[args.buf].buftype ~= "" or name == "" or name:match "^%w[%w+.-]*://" then
                return
            end
            local path = vim.uv.fs_realpath(name) or name
            local parent = vim.fs.dirname(path)
            if parent and vim.fn.isdirectory(parent) == 0 then
                vim.fn.mkdir(parent, "p")
            end
        end,
        desc = "Create missing parent directories when saving a normal file",
    })
    api.nvim_create_autocmd("FileType", {
        group = group,
        pattern = { "help", "man", "qf", "checkhealth", "lspinfo", "gitsigns-blame", "notify" },
        callback = function(args)
            vim.bo[args.buf].buflisted = false
            vim.keymap.set(
                "n",
                "q",
                "<cmd>close<CR>",
                { buffer = args.buf, silent = true, desc = "Close utility window" }
            )
        end,
    })
end

return M
