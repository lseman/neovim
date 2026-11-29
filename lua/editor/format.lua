-- Conform owns formatter execution; this module owns when and how we invoke it.
local M = {}
local api = vim.api

function M.decision(buf, mode, force)
    buf = buf and buf ~= 0 and buf or api.nvim_get_current_buf()
    mode = mode or "manual"
    local reasons = {}
    local function skip(reason)
        reasons[#reasons + 1] = reason
    end
    if not api.nvim_buf_is_valid(buf) or not api.nvim_buf_is_loaded(buf) then
        return { allowed = false, reasons = { "buffer is not loaded" } }
    end
    if vim.bo[buf].buftype ~= "" then
        skip "utility buffer"
    end
    if not vim.bo[buf].modifiable then
        skip "buffer is not modifiable"
    end
    local ft = vim.bo[buf].filetype
    if mode == "save" then
        if vim.g.disable_autoformat then
            skip "global autoformat is disabled"
        end
        if vim.b[buf].disable_autoformat then
            skip "buffer autoformat is disabled"
        end
        if ft == "sql" or ft == "terraform" then
            skip("autoformat is disabled for " .. ft)
        end
    end
    if not force then
        if vim.b[buf].large_file or api.nvim_buf_line_count(buf) > 20000 or require("editor.buffer").is_large(buf) then
            skip "buffer exceeds formatting size limits"
        end
        local path = api.nvim_buf_get_name(buf)
        for _, part in ipairs({ "/node_modules/", "/.git/", "/.venv/", "/site-packages/" }) do
            if path:find(part, 1, true) then
                skip("vendor/generated path: " .. part)
                break
            end
        end
    end
    return {
        allowed = #reasons == 0,
        reasons = reasons,
        options = {
            bufnr = buf,
            async = mode ~= "save",
            timeout_ms = mode ~= "save" and 2500 or (ft == "python" and 1500 or 800),
            lsp_format = ft == "python" and "never" or "fallback",
        },
    }
end

function M.on_save(buf)
    local decision = M.decision(buf, "save")
    return decision.allowed and decision.options or nil
end

function M.format(opts)
    opts = opts or {}
    local decision = M.decision(opts.bufnr, opts.range and "range" or "manual", opts.force)
    if not decision.allowed then
        vim.notify("Formatting skipped: " .. table.concat(decision.reasons, "; "), vim.log.levels.INFO)
        return false
    end
    local options = decision.options
    options.range = opts.range
    return require("conform").format(options)
end

function M.info(buf)
    buf = buf and buf ~= 0 and buf or api.nvim_get_current_buf()
    local conform = require "conform"
    local save, manual = M.decision(buf, "save"), M.decision(buf, "manual")
    local lines = {
        "Root: " .. require("editor.root").get(buf),
        "On save: " .. (save.allowed and "enabled" or table.concat(save.reasons, "; ")),
        "Manual/range: " .. (manual.allowed and "enabled" or table.concat(manual.reasons, "; ")),
        "LSP formatting: " .. manual.options.lsp_format,
    }
    local selected, lsp = conform.list_formatters_to_run(buf)
    local active = {}
    for _, item in ipairs(selected) do
        active[item.name] = true
    end
    for _, name in ipairs(conform.list_formatters_for_buffer(buf)) do
        local item = conform.get_formatter_info(name, buf)
        lines[#lines + 1] = string.format(
            "%s %s: %s%s",
            active[name] and "[selected]" or "[inactive]",
            name,
            item.command or "Lua formatter",
            item.available and "" or (" — " .. (item.available_msg or "unavailable"))
        )
        if item.cwd then
            lines[#lines + 1] = "  Formatter cwd: " .. item.cwd
        end
    end
    if lsp then
        lines[#lines + 1] = "[selected] LSP fallback"
    end
    if #selected == 0 and not lsp then
        lines[#lines + 1] = "No formatter is currently available."
    end
    lines[#lines + 1] = "Manual commands ignore autoformat toggles; bang bypasses size/vendor guards."
    vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO, { title = "Formatting policy" })
    return lines
end

function M.setup()
    api.nvim_create_user_command("FormatInfo", function()
        M.info()
    end, { desc = "Explain formatter selection and skip rules" })
    api.nvim_create_user_command("Format", function(args)
        M.format({ force = args.bang })
    end, { bang = true, desc = "Format buffer; bang bypasses resource guards" })
    api.nvim_create_user_command("FormatRange", function(args)
        local buf = api.nvim_get_current_buf()
        local line = api.nvim_buf_get_lines(buf, args.line2 - 1, args.line2, false)[1] or ""
        M.format({
            bufnr = buf,
            force = args.bang,
            range = {
                start = { args.line1, 0 },
                ["end"] = { args.line2, #line },
            },
        })
    end, { range = true, bang = true, desc = "Format explicit line range; bang bypasses resource guards" })
end

return M
