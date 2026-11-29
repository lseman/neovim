local M = {}

function M.line()
    require("features.notebooks.kernel").with_kernel(function(kernel)
        vim.api.nvim_cmd({ cmd = "MoltenEvaluateLine", args = { kernel } }, {})
    end)
end

function M.cell()
    require("features.notebooks.kernel").with_kernel(function()
        require("quarto.runner").run_cell()
    end)
end

function M.all()
    require("features.notebooks.kernel").with_kernel(function(kernel)
        require("features.notebooks.progress").run("Running notebook", "Evaluating all cells…", function()
            vim.fn.MoltenEvaluateRange(kernel, 1, vim.api.nvim_buf_line_count(0))
        end)
    end)
end

function M.restart_all()
    require("features.notebooks.kernel").restart(function()
        M.all()
    end)
end

function M.visual()
    require("features.notebooks.kernel").with_kernel(function(kernel)
        vim.api.nvim_cmd({ cmd = "MoltenEvaluateVisual", args = { kernel } }, {})
    end)
end

function M.prepare()
    vim.opt_local.spell = false
    vim.opt_local.conceallevel = 0
    pcall(vim.cmd, "RenderMarkdown buf_disable")
    pcall(function()
        require("quarto").activate()
    end)
    vim.notify("Notebook mode ready. Use :MoltenInit to pick a kernel.", vim.log.levels.INFO)
end

return M
