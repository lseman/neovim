local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local uv = vim.uv
local temp = vim.fn.tempname() .. " recovery ' $literal"
vim.fn.mkdir(temp, "p")
local path = temp .. "/work.ipynb"
local directory = temp .. "/checkpoints"
local exported = temp .. "/recovered copy.ipynb"
local function md(id, source)
    return { id = id, cell_type = "markdown", source = source, metadata = vim.empty_dict() }
end
local function code(id, source)
    return {
        id = id,
        cell_type = "code",
        source = source,
        metadata = vim.empty_dict(),
        outputs = { { output_type = "stream", name = "stdout", text = "saved output" } },
        execution_count = 1,
    }
end
vim.fn.writefile({
    vim.json.encode({
        nbformat = 4,
        nbformat_minor = 5,
        metadata = vim.empty_dict(),
        cells = {
            md("heading", "# Chapter"),
            code("source", "value = 1\nsecond = 2"),
            code("output", "value + 1"),
            md("next", "# Next chapter"),
        },
    }),
}, path)
local child = temp .. "/session.lua"
vim.fn.writefile(
    vim.split(
        [[
vim.opt.rtp:prepend(vim.env.NOTEBOOK_ROOT .. "/local/notebook.nvim")
local api = vim.api
local notebook = require "notebook"
notebook.setup({ auto_open = true, images = false, math = false, python = "/not-a-python",
    recovery_dir = vim.env.NOTEBOOK_RECOVERY_DIR, recovery_delay = 20 })
vim.cmd.edit(vim.fn.fnameescape(vim.env.NOTEBOOK_FILE))
local state = assert(notebook.state())
local buf = state.buf
local function select(index)
    local win = vim.fn.bufwinid(buf)
    if win > 0 then api.nvim_set_current_win(win) else api.nvim_set_current_buf(buf) end
    api.nvim_win_set_cursor(0, { state.spans[index].source + 1, 0 })
end
local function checkpoint()
    assert(vim.wait(3000, function()
        if vim.fn.filereadable(state.recovery.file) == 0 then return false end
        local record = vim.json.decode(table.concat(vim.fn.readfile(state.recovery.file), "\n"))
        return #record.drafts > 0
    end, 20), "typing must checkpoint drafts without :write or explicit flush")
    assert(vim.uv.fs_stat(state.recovery.file).mode % 512 == 384, "recovery files must be private")
    if vim.env.NOTEBOOK_TEST_MODE == "produce" then
        local sequence, model_file = state.recovery.model_sequence, state.recovery.model_file
        api.nvim_buf_set_lines(api.nvim_get_current_buf(), -1, -1, false, { "# latest draft" })
        assert(vim.wait(3000, function()
            local record = vim.json.decode(table.concat(vim.fn.readfile(state.recovery.file), "\n"))
            return record.drafts[1].source:find("# latest draft", 1, true)
        end, 20), "subsequent typing must update the checkpoint")
        assert(state.recovery.model_sequence == sequence and state.recovery.model_file == model_file,
            "typing must reuse the immutable model snapshot instead of rewriting saved outputs")
    end

    vim.fn.writefile({ "ready" }, vim.env.NOTEBOOK_READY)
    vim.wait(60000, function() return false end, 100)
    error "producer must be killed by the test"
end
local mode = vim.env.NOTEBOOK_TEST_MODE
if mode == "produce" then
    select(2)
    notebook.cell_action("duplicate")
    assert(#state.doc.data.cells == 5)
    select(4)
    notebook.toggle_output()
    notebook.fold_section(true)
    select(2)
    local editor = notebook.edit()
    api.nvim_buf_set_lines(editor, 0, -1, false, { "value = 999", "unsaved = True" })
    api.nvim_win_set_cursor(0, { 2, 3 })
    checkpoint()
elseif mode == "live_reader" then
    assert(#state.doc.data.cells == 4 and not state.doc.dirty)
    for _, editor in pairs(state.edits) do
        assert(not vim.bo[editor].modified, "do not restore another live writer's source drafts")
    end
    local candidates = state.recovery:candidates()
    assert(#candidates == 1 and candidates[1].live)
    assert(not pcall(notebook.recover))
elseif mode == "restore" then
    assert(#state.doc.data.cells == 5 and state.doc.dirty)
    assert(state.output_views[4].collapsed)
    local editor = assert(state.edits[2], "unapplied cell draft was not recovered")
    assert(vim.bo[editor].modified and api.nvim_buf_get_lines(editor, 0, -1, false)[1] == "value = 999")
    assert(state.doc.data.cells[2].source == "value = 1\nsecond = 2", "recovery must not silently commit editor text")
    assert(api.nvim_get_current_buf() == editor and api.nvim_win_get_cursor(0)[1] == 2 and api.nvim_win_get_cursor(0)[2] == 3)
    local closed = require("notebook.outline").capture(state)
    assert(#closed == 1 and closed[1].title == "Chapter", "section folds must recover")
    assert(api.nvim_buf_get_lines(editor, 2, 3, false)[1] == "# latest draft")
    assert(not state.worker, "draft recovery must never run code")
    assert(not pcall(notebook.save), "unapplied draft still requires applying before saving")
    notebook.apply_edits()
    notebook.save()
    assert(not state.doc.dirty and not vim.bo[editor].modified)
    assert(vim.fn.filereadable(state.recovery.file) == 0, "saving retires the current recovery checkpoint")
    assert(#state.recovery:candidates() == 0, "recovery handoff retires the original crashed writer's checkpoint")
elseif mode == "reopen_clean" then
    assert(#state.doc.data.cells == 5 and not state.doc.dirty)
    assert(state.output_views[4].collapsed and #require("notebook.outline").capture(state) == 1)
    assert(vim.b.notebook_cell == 2 and api.nvim_win_get_cursor(0)[1] == 2)
    assert(not vim.bo.modified and not state.worker, "clean view preferences restore without running code")
elseif mode == "discard" then
    local editor = assert(state.edits[2])
    assert(vim.bo[editor].modified and not pcall(notebook.reload, false))
    notebook.reload(true)
    assert(not state.doc.dirty and not vim.bo[editor].modified and not state.worker)
    assert(#state.recovery:candidates() == 0 and vim.fn.filereadable(state.recovery.file) == 0,
        "explicit reload discards this session's recovery without resurrecting it")
elseif mode == "produce_conflict" then
    select(2)
    local editor = notebook.edit()
    api.nvim_buf_set_lines(editor, 0, -1, false, { "conflicting_draft = 100" })
    checkpoint()
elseif mode == "conflict" then
    assert(state.doc.data.cells[2].source == "external_change = 200" and not state.doc.dirty)
    for _, editor in pairs(state.edits) do
        assert(not vim.bo[editor].modified, "changed files must not recover unapplied drafts automatically")
    end
    notebook.recover()
    assert(api.nvim_get_current_buf() ~= buf and vim.wo.diff and not vim.bo.modifiable, "conflicting drafts open a read-only comparison")
    assert(not pcall(notebook.run), "comparison buffers must not execute notebook code")
    notebook.recovery_export(vim.env.NOTEBOOK_EXPORT)
    local saved = require("notebook.document").load(vim.env.NOTEBOOK_EXPORT)
    assert(saved.data.cells[2].source == "conflicting_draft = 100")
    assert(not pcall(notebook.recovery_export, vim.env.NOTEBOOK_EXPORT), "exports must refuse overwriting existing files")
    local disk = require("notebook.document").load(vim.env.NOTEBOOK_FILE)
    assert(disk.data.cells[2].source == "external_change = 200" and disk.data.metadata.external)
    notebook.recovery_discard()
    vim.fn.maparg("q", "n", false, true).callback()
    assert(notebook.state() == state)
    assert(#state.recovery:candidates() == 0 and not state.worker)
end
]],
        "\n",
        { plain = true }
    ),
    child
)
local owned = {}
local function run(mode, producing)
    local ready = temp .. "/ready-" .. mode
    vim.fn.delete(ready)
    local process = vim.system({ vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-l", child }, {
        text = true,
        env = {
            NOTEBOOK_ROOT = root,
            NOTEBOOK_FILE = path,
            NOTEBOOK_RECOVERY_DIR = directory,
            NOTEBOOK_TEST_MODE = mode,
            NOTEBOOK_READY = ready,
            NOTEBOOK_EXPORT = exported,
        },
    })
    owned[process] = true
    if producing then
        assert(
            vim.wait(5000, function()
                return vim.fn.filereadable(ready) == 1
            end, 20),
            "producer did not checkpoint: " .. mode
        )
        return process
    end
    local result = process:wait(10000)
    owned[process] = nil
    assert(result.code == 0, mode .. ": " .. (result.stderr or "") .. (result.stdout or ""))
end
local ok, err = xpcall(function()
    local first = run("produce", true)
    run "live_reader"
    first:kill(9)
    first:wait(3000)
    run "restore"
    local second = run("produce_conflict", true)
    second:kill(9)
    second:wait(3000)
    owned[second] = nil
    local data = vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
    data.cells[2].source, data.metadata.external = "external_change = 200", true
    vim.fn.writefile({ vim.json.encode(data) }, path)
    run "conflict"
end, debug.traceback)
for process in pairs(owned) do
    pcall(process.kill, process, 9)
    pcall(process.wait, process, 1000)
end
vim.fn.delete(temp, "rf")
assert(ok, err)
print "PASS: real crash recovery, unsaved cell drafts, model/view/fold state, private checkpoints, live writers, save cleanup, conflict comparison, and safe export"
