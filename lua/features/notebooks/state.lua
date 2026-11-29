local M = {}

local function state_path(legacy)
    local file = vim.api.nvim_buf_get_name(0)
    if file == "" and not legacy then
        vim.notify("Name the buffer before saving or loading Molten state.", vim.log.levels.WARN)
        return
    end
    if not legacy then
        local path = vim.fs.normalize(vim.fn.fnamemodify(file, ":p"))
        return vim.fs.joinpath(vim.g.molten_save_path, vim.fn.sha256(path) .. ".json")
    end
    local name = file ~= "" and vim.fn.fnamemodify(file, ":t:r") or "scratch"
    local safe = name:gsub("[^%w_.-]", "_")
    return vim.g.molten_save_path .. "/" .. safe .. ".json"
end

function M.setup()
    vim.api.nvim_create_user_command("MoltenStateSave", function()
        local path = state_path()
        if not path then
            return
        end
        vim.fn.mkdir(vim.g.molten_save_path, "p")
        vim.cmd("MoltenSave " .. vim.fn.fnameescape(path))
    end, {
        desc = "Save Molten state for this buffer",
    })

    vim.api.nvim_create_user_command("MoltenStateLoad", function(args)
        local path = state_path(args.bang)
        if path then
            vim.cmd("MoltenLoad " .. vim.fn.fnameescape(path))
        end
    end, {
        desc = "Load Molten state (use ! for a legacy save)",
        bang = true,
    })
end

return M
