local M = {}

function M.open(opts)
    local api = vim.api
    local source = api.nvim_get_current_buf()
    local path = api.nvim_buf_get_name(source)
    if path == "" then
        return vim.notify("Save this file before previewing with Quarto.", vim.log.levels.WARN)
    end
    local context = require("features.python.context").resolve(source, "quarto")
    local root = vim.fs.root(path, { "_quarto.yml", "_quarto.yaml" })
    local args = (opts or {}).args or ""
    local config_file = root and vim.fs.find({ "_quarto.yml", "_quarto.yaml" }, { path = root })[1]
    local lines = config_file and vim.fn.readfile(config_file) or api.nvim_buf_get_lines(source, 0, 500, false)
    if table.concat(lines, "\n"):find "render%-on%-save:%s*false" and not args:find("--no-watch-inputs", 1, true) then
        args = args .. " --no-watch-inputs"
    end
    local previous = vim.b[source].quartoOutputBuf
    if previous and api.nvim_buf_is_valid(previous) then
        api.nvim_buf_delete(previous, { force = true })
    end
    local tab = api.nvim_get_current_tabpage()
    vim.cmd "tabnew"
    local output = api.nvim_get_current_buf()
    local command = vim.fn.shellescape(context.executable)
        .. " preview "
        .. vim.fn.shellescape(root or path)
        .. " "
        .. args
    vim.fn.jobstart(command, {
        term = true,
        cwd = root or context.root,
        env = context.env,
        on_exit = function(_, code)
            if code ~= 0 then
                vim.schedule(function()
                    vim.notify("Quarto preview exited with code " .. code, vim.log.levels.ERROR)
                end)
            end
        end,
    })
    api.nvim_set_current_tabpage(tab)
    vim.b[source].quartoOutputBuf = output
    local group = api.nvim_create_augroup("ProjectQuartoPreview", { clear = false })
    api.nvim_clear_autocmds({ group = group, buffer = source })
    if QuartoConfig.closePreviewOnExit then
        api.nvim_create_autocmd({ "QuitPre", "BufWipeout" }, {
            group = group,
            buffer = source,
            once = true,
            callback = function()
                if api.nvim_buf_is_valid(output) then
                    api.nvim_buf_delete(output, { force = true })
                end
            end,
        })
    end
end

return M
