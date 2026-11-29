local M = {}

local prompt_active = false

local function notify_kernel_missing()
    vim.notify("No Jupyter kernels found. Install one, then run :MoltenInit.", vim.log.levels.WARN)
end

local function setup_highlights()
    vim.api.nvim_set_hl(0, "MoltenKernelPickerTitle", { link = "Title", default = true })
    vim.api.nvim_set_hl(0, "MoltenKernelPickerNumber", { link = "Number", default = true })
    vim.api.nvim_set_hl(0, "MoltenKernelPickerNew", { link = "DiagnosticOk", default = true })
    vim.api.nvim_set_hl(0, "MoltenKernelPickerShared", { link = "DiagnosticInfo", default = true })
    vim.api.nvim_set_hl(0, "MoltenKernelPickerMuted", { link = "Comment", default = true })
    vim.api.nvim_set_hl(0, "MoltenKernelPickerName", { link = "Identifier", default = true })
    vim.api.nvim_set_hl(0, "MoltenKernelPickerBorder", { link = "FloatBorder", default = true })
end

function M.buffer_kernels()
    local ok, kernels = pcall(vim.fn.MoltenRunningKernels, true)
    return ok and kernels or {}
end

local function available_kernel_choices()
    local choices = {}

    local available_ok, available = pcall(vim.fn.MoltenAvailableKernels)
    if available_ok then
        for _, kernel in ipairs(available) do
            choices[#choices + 1] = { name = kernel, shared = false }
        end
    end

    local running_ok, running = pcall(vim.fn.MoltenRunningKernels)
    if running_ok then
        for _, kernel in ipairs(running) do
            choices[#choices + 1] = { name = kernel, shared = true }
        end
    end

    return choices
end

local function choice_kind(choice)
    return choice.shared and "RUNNING" or "NEW"
end

local function close_picker(win, callback, choice)
    if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
    end

    prompt_active = false

    if callback then
        callback(choice)
    end
end

local function pick_kernel(choices, callback, title)
    if prompt_active then
        return
    end

    prompt_active = true
    setup_highlights()

    local title_line = title or "Choose a kernel to start"
    local lines = { "  " .. title_line, "  Select the kernel for this buffer.", "" }
    for index, choice in ipairs(choices) do
        lines[#lines + 1] = string.format("  %d  %-7s  %s", index, choice_kind(choice), choice.name)
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "  Enter select   1-9 choose   Esc/q cancel"

    local width = 0
    for _, line in ipairs(lines) do
        width = math.max(width, vim.api.nvim_strwidth(line))
    end
    width = math.min(math.max(width + 4, 44), math.max(vim.o.columns - 4, 20))

    local height = #lines
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].filetype = "molten_kernel_picker"
    vim.bo[buf].modifiable = false

    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        width = width,
        height = height,
        row = math.floor((vim.o.lines - height) / 2),
        col = math.floor((vim.o.columns - width) / 2),
        style = "minimal",
        border = {
            { "╭", "MoltenKernelPickerBorder" },
            { "─", "MoltenKernelPickerBorder" },
            { "╮", "MoltenKernelPickerBorder" },
            { "│", "MoltenKernelPickerBorder" },
            { "╯", "MoltenKernelPickerBorder" },
            { "─", "MoltenKernelPickerBorder" },
            { "╰", "MoltenKernelPickerBorder" },
            { "│", "MoltenKernelPickerBorder" },
        },
        title = " Molten Kernel ",
        title_pos = "center",
        footer = " " .. #choices .. " available ",
        footer_pos = "right",
    })

    vim.wo[win].cursorline = true
    vim.wo[win].wrap = false
    vim.wo[win].winhighlight = "Normal:NormalFloat,FloatBorder:MoltenKernelPickerBorder,CursorLine:Visual"
    vim.api.nvim_win_set_cursor(win, { 4, 0 })

    vim.api.nvim_buf_add_highlight(buf, -1, "MoltenKernelPickerTitle", 0, 2, -1)
    vim.api.nvim_buf_add_highlight(buf, -1, "MoltenKernelPickerMuted", 1, 2, -1)
    vim.api.nvim_buf_add_highlight(buf, -1, "MoltenKernelPickerMuted", #lines - 1, 2, -1)
    for index, choice in ipairs(choices) do
        local line = index + 2
        vim.api.nvim_buf_add_highlight(buf, -1, "MoltenKernelPickerNumber", line, 2, 3)
        vim.api.nvim_buf_add_highlight(
            buf,
            -1,
            choice.shared and "MoltenKernelPickerShared" or "MoltenKernelPickerNew",
            line,
            5,
            12
        )
        vim.api.nvim_buf_add_highlight(buf, -1, "MoltenKernelPickerName", line, 14, -1)
    end

    local function selected_choice()
        local line = vim.api.nvim_win_get_cursor(win)[1]
        local index = line - 3
        return choices[index]
    end

    local function move(delta)
        local line = vim.api.nvim_win_get_cursor(win)[1]
        line = math.min(math.max(line + delta, 4), #choices + 3)
        vim.api.nvim_win_set_cursor(win, { line, 0 })
    end

    local map_opts = { buffer = buf, nowait = true, silent = true }
    vim.keymap.set("n", "<CR>", function()
        close_picker(win, callback, selected_choice())
    end, map_opts)
    for _, key in ipairs({ "q", "<Esc>" }) do
        vim.keymap.set("n", key, function()
            close_picker(win, callback)
        end, map_opts)
    end
    for _, key in ipairs({ "j", "<Down>" }) do
        vim.keymap.set("n", key, function()
            move(1)
        end, map_opts)
    end
    for _, key in ipairs({ "k", "<Up>" }) do
        vim.keymap.set("n", key, function()
            move(-1)
        end, map_opts)
    end
    for index = 1, math.min(#choices, 9) do
        vim.keymap.set("n", tostring(index), function()
            close_picker(win, callback, choices[index])
        end, map_opts)
    end

    vim.api.nvim_create_autocmd("WinClosed", {
        pattern = tostring(win),
        once = true,
        callback = function()
            prompt_active = false
        end,
    })
end

function M.init(choice)
    if choice.shared then
        vim.api.nvim_cmd({ cmd = "MoltenInit", args = { "shared", choice.name } }, {})
    else
        vim.api.nvim_cmd({ cmd = "MoltenInit", args = { choice.name } }, {})
    end
end

local pending = {}

local function in_buffer(bufnr, run)
    if vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_is_loaded(bufnr) then
        return vim.api.nvim_buf_call(bufnr, run)
    end
end

local function bind_source(run)
    local bufnr = vim.api.nvim_get_current_buf()
    local cursor = vim.api.nvim_win_get_cursor(0)
    local tick = vim.api.nvim_buf_get_changedtick(bufnr)
    return function(kernel)
        if not vim.api.nvim_buf_is_valid(bufnr) or vim.api.nvim_buf_get_changedtick(bufnr) ~= tick then
            vim.notify("Notebook changed while waiting for its kernel; run the command again.", vim.log.levels.INFO)
            return
        end
        in_buffer(bufnr, function()
            local win = vim.api.nvim_get_current_win()
            local previous = vim.api.nvim_win_get_cursor(win)
            vim.api.nvim_win_set_cursor(win, cursor)
            local ok, err = pcall(run, kernel)
            if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == bufnr then
                vim.api.nvim_win_set_cursor(win, previous)
            end
            if not ok then
                error(err)
            end
        end)
    end
end

local function await_kernel(bufnr, run, start)
    if not vim.api.nvim_buf_is_valid(bufnr) then
        return
    end
    if pending[bufnr] then
        pending[bufnr].runs[#pending[bufnr].runs + 1] = run
        return
    end
    local state = { runs = { run } }
    pending[bufnr] = state
    local timer = vim.uv.new_timer()
    local ready, deleted
    local function finish(kernel, message)
        if pending[bufnr] ~= state then
            return
        end
        pending[bufnr] = nil
        timer:stop()
        timer:close()
        if ready then
            pcall(vim.api.nvim_del_autocmd, ready)
        end
        if deleted then
            pcall(vim.api.nvim_del_autocmd, deleted)
        end
        if message then
            vim.notify(message, vim.log.levels.WARN)
        end
        if kernel then
            for _, callback in ipairs(state.runs) do
                in_buffer(bufnr, function()
                    callback(kernel)
                end)
            end
        end
    end
    ready = vim.api.nvim_create_autocmd("User", {
        pattern = "MoltenKernelReady",
        callback = function(event)
            local kernel = event.data and event.data.kernel_id
            -- Defer until MoltenInit has returned and the exact new id is known.
            vim.schedule(function()
                if kernel and kernel == state.kernel then
                    finish(kernel)
                end
            end)
        end,
    })
    deleted = vim.api.nvim_create_autocmd("BufWipeout", {
        buffer = bufnr,
        once = true,
        callback = function()
            finish()
        end,
    })
    timer:start(
        30000,
        0,
        vim.schedule_wrap(function()
            finish(nil, "Timed out waiting for the notebook kernel")
        end)
    )
    local ok, result = pcall(in_buffer, bufnr, function()
        local kernel, ready_now = start()
        return { kernel = kernel, ready = ready_now }
    end)
    if not ok then
        finish(nil, tostring(result))
        return
    end
    state.kernel = result and result.kernel
    if not state.kernel then
        finish(nil, "Molten did not attach the selected kernel to this buffer")
    elseif result.ready then
        finish(state.kernel)
    end
end

local function launch(choice, bufnr, run)
    if not choice then
        return
    end
    await_kernel(bufnr, run, function()
        local before = M.buffer_kernels()
        M.init(choice)
        for _, kernel in ipairs(M.buffer_kernels()) do
            if (choice.shared and kernel == choice.name) or not vim.tbl_contains(before, kernel) then
                return kernel, choice.shared
            end
        end
    end)
end

function M.with_kernel(run)
    run = bind_source(run)
    local bufnr = vim.api.nvim_get_current_buf()
    if pending[bufnr] then
        pending[bufnr].runs[#pending[bufnr].runs + 1] = run
        return
    end
    local kernels = M.buffer_kernels()
    if #kernels > 0 then
        run(kernels[1])
        return
    end
    local choices = available_kernel_choices()
    if #choices == 0 then
        notify_kernel_missing()
        return
    end
    if #choices == 1 then
        launch(choices[1], bufnr, run)
    else
        pick_kernel(choices, function(choice)
            launch(choice, bufnr, run)
        end)
    end
end

function M.restart(run)
    run = bind_source(run)
    local bufnr = vim.api.nvim_get_current_buf()
    local kernel = M.buffer_kernels()[1]
    if not kernel then
        vim.notify("No running kernel to restart. Use :MoltenInit first.", vim.log.levels.WARN)
        return
    end
    await_kernel(bufnr, run, function()
        vim.api.nvim_cmd({ cmd = "MoltenRestart", bang = true, args = { kernel } }, {})
        return kernel, false
    end)
end

function M.prompt_init(kernels, title)
    local bufnr = vim.api.nvim_get_current_buf()
    local choices = vim.tbl_map(function(kernel)
        return { name = kernel[1], shared = kernel[2] }
    end, kernels)

    pick_kernel(choices, function(choice)
        if choice then
            in_buffer(bufnr, function()
                M.init(choice)
            end)
        end
    end, title or "Choose a kernel to start")
end

function M.prompt_init_and_run(kernels, title, command)
    if title == "You Need to Initialize a Kernel First:" then
        title = "Choose a kernel to start"
    end

    local choices = vim.tbl_map(function(kernel)
        return { name = kernel[1], shared = kernel[2] }
    end, kernels)

    local bufnr = vim.api.nvim_get_current_buf()
    local run = bind_source(function(kernel)
        vim.cmd(command:gsub("%%k", function()
            return kernel
        end))
    end)
    pick_kernel(choices, function(choice)
        launch(choice, bufnr, run)
    end, title)
end

return M
