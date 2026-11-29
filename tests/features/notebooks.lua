-- Run: nvim --headless -u NONE -i NONE -l tests/features/notebooks.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local api = vim.api
local source = api.nvim_get_current_buf()
local cells = require "features.notebooks.cells"
api.nvim_buf_set_lines(source, 0, -1, false, {
    "# Notebook",
    "````markdown",
    "```{python}",
    "example",
    "```",
    "````",
    "```python",
    "example",
    "```",
    "```{python}",
    "",
    "print(1)",
    "```",
    "   ~~~{r}",
    "summary(x)",
    "   ~~~",
    "```{python}",
    "print(2)",
    "```",
})
local listed = cells.list(source)
assert(#listed == 3 and listed[1].lnum == 10 and listed[2].lnum == 14 and listed[3].lnum == 17)
assert(listed[1].preview == "print(1)" and listed[1].end_lnum == 13)
api.nvim_win_set_cursor(0, { 1, 0 })
assert(cells.jump("python").lnum == 10)
assert(cells.jump("python").lnum == 17)
assert(cells.jump(nil, true).lang == "r")
local picked
Snacks = { picker = {
    pick = function(opts)
        picked = opts.items
    end,
} }
cells.pick()
assert(#picked == #listed and picked[1].pos[1] == 10)

-- Exercise kernel ownership through real Neovim commands and autocommands.
local attached, serial, init_count = {}, 0, 0
local available, running = { "python3" }, {}
vim.fn.MoltenAvailableKernels = function()
    return available
end
vim.fn.MoltenRunningKernels = function(local_only)
    return local_only and (attached[api.nvim_get_current_buf()] or {}) or running
end
api.nvim_create_user_command("MoltenInit", function(args)
    init_count = init_count + 1
    serial = serial + 1
    attached[api.nvim_get_current_buf()] = { args.fargs[1] == "shared" and args.fargs[2] or ("python3_" .. serial) }
end, { nargs = "*" })
local restarted
api.nvim_create_user_command("MoltenRestart", function(args)
    restarted = args.args
end, { nargs = "*", bang = true })
local kernel = require "features.notebooks.kernel"
local calls = {}
local function evaluate(id)
    calls[#calls + 1] = { buf = api.nvim_get_current_buf(), id = id, row = api.nvim_win_get_cursor(0)[1] }
end
local function ready(id)
    api.nvim_exec_autocmds("User", { pattern = "MoltenKernelReady", data = { kernel_id = id } })
    vim.wait(10)
end
kernel.with_kernel(evaluate)
kernel.with_kernel(evaluate)
assert(init_count == 1 and #calls == 0, "concurrent requests share initialization")
api.nvim_win_set_cursor(0, { 17, 0 })
local other = api.nvim_create_buf(true, false)
api.nvim_set_current_buf(other)
ready "unrelated"
assert(#calls == 0)
ready "python3_1"
assert(#calls == 2 and calls[1].buf == source and calls[1].row == 14 and api.nvim_get_current_buf() == other)
api.nvim_set_current_buf(source)
assert(api.nvim_win_get_cursor(0)[1] == 17, "ready callbacks preserve the user cursor")
api.nvim_set_current_buf(other)
assert(#api.nvim_get_autocmds({ event = "User", pattern = "MoltenKernelReady" }) == 0)

-- Restart waits for the exact kernel and retains the original buffer.
api.nvim_set_current_buf(source)
kernel.restart(evaluate)
assert(restarted == "python3_1")
api.nvim_set_current_buf(other)
ready "unrelated"
assert(#calls == 2)
ready "python3_1"
assert(#calls == 3 and calls[3].buf == source)

-- Deleting a source buffer cancels pending readiness callbacks.
kernel.with_kernel(evaluate)
api.nvim_buf_delete(other, { force = true })
ready "python3_2"
assert(#calls == 3)
assert(#api.nvim_get_autocmds({ event = "User", pattern = "MoltenKernelReady" }) == 0)

-- Sharing an existing kernel does not wait for a ready event that will never fire.
local shared = api.nvim_create_buf(true, false)
api.nvim_set_current_buf(shared)
available, running = {}, { "shared" }
kernel.with_kernel(evaluate)
assert(#calls == 4 and calls[4].buf == shared and calls[4].id == "shared")

-- Both Molten prompt entry points use the same readiness path.
local prompted = api.nvim_create_buf(true, false)
api.nvim_set_current_buf(prompted)
local prompted_calls = {}
api.nvim_create_user_command("KernelTest", function(args)
    prompted_calls[#prompted_calls + 1] = { buf = api.nvim_get_current_buf(), id = args.args }
end, { nargs = "*" })
kernel.prompt_init_and_run({ { "python3", false } }, "Choose", "KernelTest %k")
local picker = api.nvim_get_current_buf()
for _, map in ipairs(api.nvim_buf_get_keymap(picker, "n")) do
    if map.lhs == "1" then
        map.callback()
        break
    end
end
api.nvim_set_current_buf(source)
ready "unrelated"
assert(#prompted_calls == 0)
ready(attached[prompted][1])
assert(#prompted_calls == 1 and prompted_calls[1].buf == prompted)

-- Edits invalidate a queued evaluation instead of running at a stale location.
local changed = api.nvim_create_buf(true, false)
api.nvim_set_current_buf(changed)
available, running = { "python3" }, {}
kernel.with_kernel(evaluate)
api.nvim_buf_set_lines(changed, 0, -1, false, { "changed while starting" })
ready(attached[changed][1])
assert(#calls == 4)
assert(#api.nvim_get_autocmds({ event = "User", pattern = "MoltenKernelReady" }) == 0)
api.nvim_set_current_buf(shared)

local finished = 0
package.loaded["fidget.progress"] = {
    handle = {
        create = function()
            return {
                finish = function()
                    finished = finished + 1
                end,
            }
        end,
    },
}
api.nvim_create_namespace "molten-extmarks"
require("features.notebooks.progress").run("test", "test", function() end)
api.nvim_buf_delete(shared, { force = true })
assert(finished == 1, "deleting a notebook finishes progress and releases its timer")
print "PASS: shared cell parsing/navigation, kernel isolation/queue/restart/cancellation, progress cleanup"
