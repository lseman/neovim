local M = {}

local function notify_kernel_missing()
    vim.notify("No Jupyter kernels found. Install one, then run :MoltenInit.", vim.log.levels.WARN)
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

function M.init(choice)
    if choice.shared then
        vim.api.nvim_cmd({ cmd = "MoltenInit", args = { "shared", choice.name } }, {})
        -- The pinned Molten plugin emits no init event when sharing a kernel.
        vim.api.nvim_exec_autocmds("User", { pattern = "MoltenBufferAttached", data = { kernel_id = choice.name } })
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
        require("features.notebooks.kernel_picker").open(choices, function(choice)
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

    require("features.notebooks.kernel_picker").open(choices, function(choice)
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
    require("features.notebooks.kernel_picker").open(choices, function(choice)
        launch(choice, bufnr, run)
    end, title)
end

return M
