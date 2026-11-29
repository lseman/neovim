local M = {}

local function quarto_target()
    local path = vim.api.nvim_buf_get_name(0)

    if path == "" then
        vim.notify("Save this file before rendering with Quarto.", vim.log.levels.WARN)
        return nil
    end

    local root = vim.fs.root(0, { "_quarto.yml", "_quarto.yaml" })
    return root or path
end

function M.render(args)
    local target = quarto_target()

    if not target then
        return
    end

    local context = require("features.python.context").resolve(0, "quarto")
    local cmd = { context.executable, "render", target }

    vim.list_extend(cmd, args or {})
    vim.notify("Quarto render started", vim.log.levels.INFO)

    vim.fn.jobstart(cmd, {
        cwd = context.root,
        env = context.env,
        stdout_buffered = true,
        stderr_buffered = true,
        on_exit = function(_, code)
            local level = code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
            local message = code == 0 and "Quarto render finished" or ("Quarto render failed with code " .. code)

            vim.schedule(function()
                vim.notify(message, level)
            end)
        end,
    })
end

function M.run(method)
    require("features.notebooks.kernel").with_kernel(function()
        require("quarto.runner")[method]()
    end)
end

function M.setup()
    vim.api.nvim_create_user_command("QuartoRender", function()
        M.render()
    end, {
        desc = "Render the current Quarto file or project",
    })

    vim.api.nvim_create_user_command("QuartoRunCell", function()
        M.run "run_cell"
    end, {
        desc = "Run the current Quarto code cell",
    })

    vim.api.nvim_create_user_command("QuartoRunAbove", function()
        M.run "run_above"
    end, {
        desc = "Run all Quarto cells above the cursor",
    })

    vim.api.nvim_create_user_command("QuartoRunLine", function()
        M.run "run_line"
    end, {
        desc = "Run the current line in the Quarto code cell",
    })
end

return M
