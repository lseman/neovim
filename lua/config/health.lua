local M = {}

local function executable(name, purpose, required, source, project)
    local path = require("editor.tools").executable({ command = name, project = project }, source)
    if path then
        vim.health.ok(purpose .. ": " .. path)
    elseif required then
        vim.health.error(purpose .. ": missing " .. name)
    else
        vim.health.warn(purpose .. ": missing " .. name .. " (needed only for this workflow)")
    end
end

function M.check()
    -- Native :checkhealth opens its report before calling this module.
    local source = vim.api.nvim_get_current_buf()
    if vim.api.nvim_buf_get_name(source) == "health://" then
        local previous = vim.fn.bufnr "#"
        if previous > 0 and vim.api.nvim_buf_is_valid(previous) then
            source = previous
        end
    end
    vim.health.start "Neovim configuration"
    if vim.fn.has "nvim-0.12" == 1 then
        vim.health.ok "Neovim 0.12+ with native LSP inline completion"
    else
        vim.health.error "Neovim 0.12 or newer is required"
    end
    executable("git", "Plugin installation", true, source)
    for name, purpose in pairs({ rg = "Project search", fd = "File search" }) do
        executable(name, purpose, false, source)
    end
    local lazy = vim.fs.joinpath(vim.fn.stdpath "data", "lazy", "lazy.nvim")
    if vim.uv.fs_stat(lazy) then
        vim.health.ok "lazy.nvim installed"
    else
        vim.health.error "lazy.nvim is missing; start Neovim with this configuration to bootstrap it"
    end

    vim.health.start "Configured language servers and formatters"
    for _, tool in ipairs(require("editor.tools").plan(source)) do
        if tool.path then
            vim.health.ok(tool.command .. ": " .. tool.path .. " (" .. tool.provider .. ")")
        elseif tool.status == "fallback" then
            vim.health.info(tool.command .. ": optional fallback is not installed")
        elseif tool.status == "manual" then
            vim.health.warn(tool.command .. ": install its system toolchain")
        else
            vim.health.warn(tool.command .. ": missing; run :ToolsInstall (Mason: " .. tool.package .. ")")
        end
    end

    vim.health.start "Python and notebooks"
    executable("python3", "Python runner", false, source, "python")
    local bridge = require("config.notebook").python()
    local jupyter = require("editor.tools").executable({ command = "jupyter", project = "python" }, source)
    local bridge_jupyter = bridge and vim.fs.joinpath(vim.fs.dirname(bridge), "jupyter")
    if not jupyter and bridge_jupyter and vim.fn.executable(bridge_jupyter) == 1 then
        jupyter = bridge_jupyter
    end
    if jupyter then
        vim.health.ok("Jupyter kernelspec management: " .. jupyter)
    else
        vim.health.warn "Jupyter is unavailable; run :NotebookSetup to install the notebook runtime"
    end
    executable("magick", "Notebook image conversion", false, source)
    if bridge and bridge ~= "" and vim.fn.executable(bridge) == 1 then
        local result = vim.system({ bridge, "-c", "import jupyter_client" }, { text = true, timeout = 5000 }):wait()
        if result.code == 0 then
            vim.health.ok("Notebook bridge (jupyter-client): " .. bridge)
        else
            vim.health.warn(
                "Notebook bridge needs jupyter-client; run :NotebookSetup: " .. bridge,
                { vim.trim(result.stderr or "") }
            )
        end
    else
        vim.health.warn "No Python interpreter available for the notebook bridge; run :NotebookSetup"
    end
    local context = require("features.python.context").resolve(source)
    vim.health.info("Project Python: " .. context.executable)
    vim.health.info(
        "Project environment: " .. (context.venv or vim.env.VIRTUAL_ENV or vim.env.CONDA_DEFAULT_ENV or "system")
    )
end

return M
