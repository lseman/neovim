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
    local closed = false
    vim.fn.jobstart(command, {
        term = true,
        cwd = context.root,
        env = context.env,
        on_exit = function(_, code)
            if not closed and code ~= 0 then
                vim.schedule(function()
                    vim.notify("Quarto preview exited with code " .. code, vim.log.levels.ERROR)
                end)
            end
        end,
    })
    api.nvim_set_current_tabpage(tab)
    vim.b[source].quartoOutputBuf = output
    local group = api.nvim_create_augroup("ProjectQuartoPreview_" .. output, { clear = true })
    local function cleanup(deleting_output)
        if closed then
            return
        end
        closed = true
        api.nvim_del_augroup_by_id(group)
        if api.nvim_buf_is_valid(source) and vim.b[source].quartoOutputBuf == output then
            vim.b[source].quartoOutputBuf = nil
        end
        if not deleting_output and api.nvim_buf_is_valid(output) then
            api.nvim_buf_delete(output, { force = true })
        end
    end
    api.nvim_create_autocmd("BufWipeout", {
        group = group,
        buffer = output,
        once = true,
        callback = function()
            cleanup(true)
        end,
    })
    if QuartoConfig.closePreviewOnExit then
        api.nvim_create_autocmd("BufWipeout", {
            group = group,
            buffer = source,
            once = true,
            callback = function()
                -- Let Neovim finish choosing replacement buffers before deleting
                -- the output, which may currently be one of those replacements.
                vim.schedule(function()
                    cleanup(false)
                end)
            end,
        })
        -- WinClosed only fires for a successful close. QuitPre also fires when
        -- unsaved changes or a cancelled confirmation keep the notebook open.
        api.nvim_create_autocmd("WinClosed", {
            group = group,
            callback = function(args)
                local win = tonumber(args.match)
                if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == source then
                    vim.schedule(function()
                        if not closed and #vim.fn.win_findbuf(source) == 0 then
                            cleanup(false)
                        end
                    end)
                end
            end,
        })
    end
end

return M
