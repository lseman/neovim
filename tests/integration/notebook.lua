-- NOTEBOOK_PYTHON=/path/to/python nvim --headless -u NONE -i NONE -l tests/integration/notebook.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root .. "/local/notebook.nvim")
local api = vim.api
local notebook = require "notebook"
local python = vim.env.NOTEBOOK_PYTHON
if not python then
    local candidate = vim.fn.stdpath "data" .. "/notebook-python/bin/python"
    python = vim.fn.executable(candidate) == 1 and candidate or (vim.fn.stdpath "data" .. "/python-host/bin/python")
end
local temp = vim.fn.tempname()
vim.fn.mkdir(temp, "p")
temp = assert(vim.uv.fs_realpath(temp))
local environment = vim.env.NOTEBOOK_TEST_VENV or vim.fn.fnamemodify(python, ":p:h:h")
assert(vim.uv.fs_symlink(environment, temp .. "/.venv", { dir = true }))
local selected_python = temp .. "/.venv/bin/python"
local path = temp .. "/execute.ipynb"
local function cell(id, source)
    return {
        id = id,
        cell_type = "code",
        source = source,
        metadata = vim.empty_dict(),
        outputs = {},
        execution_count = vim.NIL,
    }
end
vim.fn.writefile({
    vim.json.encode({
        nbformat = 4,
        nbformat_minor = 5,
        metadata = {
            kernelspec = {
                name = vim.env.NOTEBOOK_KERNEL or "python3",
                display_name = "Python",
                language = "python",
            },
        },
        cells = {
            { id = "prose", cell_type = "markdown", source = "# Notebook\n\n$$x^2$$", metadata = vim.empty_dict() },
            cell(
                "setup",
                "import sys, os\nassert os.path.samefile(sys.executable, "
                    .. vim.json.encode(selected_python)
                    .. "), sys.executable\nassert os.path.samefile(sys.prefix, "
                    .. vim.json.encode(environment)
                    .. "), sys.prefix"
                    .. "\nassert os.environ['VIRTUAL_ENV'] == "
                    .. vim.json.encode(temp .. "/.venv")
                    .. (vim.env.NOTEBOOK_TEST_VENV and "\nimport numpy as np\nassert np.arange(3).sum() == 3" or "")
                    .. "\nvalue = 40\nprint('hello from kernel')"
            ),
            cell("result", "value + 2"),
        },
    }),
}, path)
notebook.setup({ python = python, recovery = false })
local buf = notebook.open(path)
local state = notebook.state(buf)
local function wait(check, message)
    assert(vim.wait(30000, check, 30), message)
    assert(not state.failed, "kernel bridge failed")
end
local function idle()
    wait(function()
        return state.ready and not state.active and #state.queue == 0
    end, "kernel did not finish")
end
local function select(index)
    api.nvim_set_current_buf(buf)
    api.nvim_win_set_cursor(0, { state.spans[index].source + 1, 0 })
end
local function result(index)
    local outputs = state.doc.data.cells[index].outputs
    for _, item in ipairs(outputs) do
        if item.output_type == "execute_result" then
            return item.data["text/plain"]
        end
    end
end
local function edit(index, code)
    select(index)
    local editor = notebook.edit()
    assert(vim.fn.maparg("<F5>", "n", false, true).buffer == 1, "cell editors use this plugin's kernel too")
    api.nvim_buf_set_lines(editor, 0, -1, false, vim.split(code, "\n", { plain = true }))
    vim.cmd.write()
    vim.cmd.close()
    api.nvim_set_current_buf(buf)
end
local ok, err = xpcall(function()
    assert(not state.worker and not package.loaded.molten and vim.fn.exists "*MoltenInit" == 0)
    notebook.run_all()
    idle()
    assert(
        (state.doc.data.cells[2].outputs[1].text or ""):find("hello from kernel", 1, true),
        vim.inspect(state.doc.data.cells[2].outputs)
    )
    assert(result(3) == "42", vim.inspect(state.doc.data.cells[3].outputs))
    assert(state.doc.data.cells[3].execution_count == 2)
    assert(state.kernel_python == selected_python, "the project venv, rather than the bridge interpreter, runs code")
    local intelligence = require "notebook.intelligence"
    local original_select, variable = vim.ui.select, nil
    vim.ui.select = function(items, opts, choose)
        for _, item in ipairs(items) do
            if item.name == "value" then
                variable = opts.format_item(item)
                choose(item)
                return
            end
        end
    end
    vim.cmd.NotebookVariables()
    wait(function()
        return variable ~= nil
    end, "variable picker timed out")
    vim.ui.select = original_select
    assert(variable:match "value%s+int%s+40" and vim.fn.getreg '"' == "value", variable)
    assert(#state.execution_history == 2 and state.execution_history[1].outcome == "ok")
    local completion
    -- A cold kernel can miss the request's short timeout, notably on CI runners.
    local deadline = vim.uv.now() + 15000
    repeat
        local done = false
        intelligence.request(state, "complete", "val", 3, function(content)
            completion, done = content, true
        end)
        wait(function()
            return done
        end, "runtime completion did not return")
        if not completion then
            vim.wait(300, function()
                return false
            end)
        end
    until completion or vim.uv.now() > deadline
    assert(completion and vim.tbl_contains(completion.matches, "value"), "completion sees live kernel variables")
    local inspected, inspected_done
    intelligence.request(state, "inspect", "value", 5, function(content)
        inspected, inspected_done = content, true
    end)
    wait(function()
        return inspected_done
    end, "runtime inspection did not return")
    assert(inspected and inspected.found and inspected.data["text/plain"], "inspection returns live object docs")
    local listed
    require("notebook.kernel").discover(python, temp, function(specs, failure)
        listed = assert(specs, failure)
    end)
    wait(function()
        return listed ~= nil
    end, "kernel discovery did not return")
    assert(listed.python3 and listed.python3.interpreter, "kernel picker lists launch executables")
    local pid = state.kernel_pid
    assert(type(pid) == "number", "kernel process identity is available")

    select(2)
    local advance_editor = notebook.edit()
    api.nvim_buf_set_lines(advance_editor, 0, -1, false, {
        "import time",
        "value = 40",
        "print('advanced', flush=True)",
        "time.sleep(1.1)",
    })
    notebook.run_advance()
    assert(
        not vim.bo[advance_editor].modified and state.doc.data.cells[2].source:find("advanced", 1, true),
        "run-and-advance applies the current unsaved cell editor"
    )
    assert(api.nvim_get_current_buf() == buf and api.nvim_win_get_cursor(0)[1] == state.spans[3].start + 1)
    assert(not pcall(notebook.cell_action, "move", { direction = -1 }), "real running kernels prevent structural edits")
    notebook.run()
    assert(require("notebook.status").labels(state)[3] == "queued #1")
    local skipped = false
    intelligence.request(state, "complete", "val", 3, function(content)
        skipped = content == nil
    end)
    assert(skipped, "busy kernel queries return immediately")
    idle()
    assert(state.execution[state.doc.data.cells[2]].elapsed >= 1 and not state.clock)
    assert(
        require("notebook.render").cell_at(state.spans, api.nvim_win_get_cursor(0)[1] - 1) == 3,
        "finishing execution must not steal focus from the next cell"
    )
    local advance_window = vim.fn.bufwinid(advance_editor)
    if advance_window > 0 then
        api.nvim_win_close(advance_window, true)
    end

    edit(3, "value + 3")
    select(3)
    notebook.run()
    idle()
    assert(result(3) == "43", "edited cells execute in the same kernel")

    edit(
        3,
        [[from IPython.display import display, Math, Markdown
display(Math(r'\frac{1}{2}'))
display(Markdown('**rich output**'))]]
    )
    select(3)
    notebook.run()
    idle()
    assert(state.doc.data.cells[3].outputs[1].data["text/latex"], "math output is retained")
    assert(state.doc.data.cells[3].outputs[2].data["text/markdown"], "Markdown output is retained")

    edit(
        3,
        "from IPython.display import display, HTML\nfrom pathlib import Path\ndisplay(HTML(Path("
            .. vim.json.encode(root .. "/tests/fixtures/dataframe-multiindex.html")
            .. ").read_text()))"
    )
    select(3)
    notebook.run()
    idle()
    wait(function()
        return #state.tables == 1
    end, "real kernel HTML output must become a rendered table")
    assert(state.tables[1].data.rows[2][1] == "east", "MultiIndex row labels survive kernel display")
    local before_toggle = vim.deepcopy(state.doc.data)
    notebook.toggle_output()
    assert(state.output_views[3].collapsed and #state.tables == 0)
    local table_buffer = notebook.table_view(1)
    assert(not vim.wo.wrap and not api.nvim_get_option_value("modifiable", { buf = table_buffer }))
    vim.fn.maparg("q", "n", false, true).callback()
    select(3)
    notebook.toggle_output()
    assert(vim.deep_equal(state.doc.data, before_toggle), "output and table views must preserve kernel results")

    edit(
        3,
        [[from IPython.display import display, Image
import base64
display(Image(data=base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGMwaLgAAAJkAYHZ8Z5+AAAAAElFTkSuQmCC')))
handle = display('before', display_id=True)
handle.update('after')]]
    )
    select(3)
    notebook.run()
    idle()
    assert(state.doc.data.cells[3].outputs[1].data["image/png"], "image MIME output is retained")
    assert(state.doc.data.cells[3].outputs[2].data["text/plain"] == "'after'", "live display updates replace output")

    select(3)
    notebook.cell_action("move", { direction = -1 })
    edit(3, "handle.update('moved')")
    select(3)
    notebook.run()
    idle()
    assert(state.doc.data.cells[2].outputs[2].data["text/plain"] == "'moved'", "display IDs follow moved cell identity")
    notebook.undo() -- source edit in the other cell
    notebook.undo() -- move, retaining the later display update
    assert(
        state.doc.data.cells[3].outputs[2].data["text/plain"] == "'moved'",
        "undoing a move preserves later kernel display updates"
    )

    edit(
        3,
        [[import sys, time
sys.stdout.write('progress 0%')
sys.stdout.flush()
time.sleep(0.08)
sys.stdout.write('\r\x1b[32mprogress 100%\x1b[0m\n')
sys.stdout.flush()]]
    )
    select(3)
    notebook.run()
    idle()
    wait(function()
        local projected = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
        return projected:find("\nprogress 100%\n", 1, true) and not projected:find("\nprogress 0%\n", 1, true)
    end, "streamed progress must overwrite its previous line")
    local raw_stream = state.doc.data.cells[3].outputs[1].text
    assert(
        raw_stream:find("\r", 1, true) and raw_stream:find("\27[32m", 1, true),
        "saved output keeps original controls"
    )
    assert(
        #api.nvim_buf_get_extmarks(buf, api.nvim_get_namespaces()["notebook.ansi"], 0, -1, {}) > 0,
        "real kernel ANSI output receives color highlights"
    )

    if vim.env.NOTEBOOK_TEST_VENV then
        edit(3, "import matplotlib.pyplot as plt\nplt.plot([0, 1, 2], [0, 1, 4])\nplt.show()")
        select(3)
        notebook.run()
        idle()
        local png = false
        for _, item in ipairs(state.doc.data.cells[3].outputs) do
            png = png or (item.data and item.data["image/png"] ~= nil)
        end
        assert(png, "Matplotlib figures must become inline PNG output")
    end

    edit(3, "import time\nprint('waiting', flush=True)\ntime.sleep(30)")
    select(3)
    notebook.run()
    wait(function()
        local item = state.doc.data.cells[3].outputs[1]
        return item and item.text and item.text:find("waiting", 1, true)
    end, "long-running cell did not start")
    notebook.interrupt()
    idle()
    local outputs = state.doc.data.cells[3].outputs
    assert(outputs[#outputs].ename == "KeyboardInterrupt", vim.inspect(outputs))

    notebook.restart()
    wait(function()
        return state.ready and state.kernel_pid ~= pid
    end, "kernel restart did not finish")
    edit(3, "'value' in globals()")
    select(3)
    notebook.run()
    idle()
    assert(result(3) == "False", "restart clears the kernel namespace")
    notebook.save()
    local saved = require("notebook.document").load(path)
    assert(saved.data.cells[3].outputs[1].data["text/plain"] == "False")
    assert(not saved.dirty)

    edit(2, "raise ValueError('stop this batch')")
    local previous_count = state.doc.data.cells[3].execution_count
    notebook.run_all()
    idle()
    assert(state.doc.data.cells[2].outputs[1].ename == "ValueError")
    assert(state.doc.data.cells[3].execution_count == previous_count, "run-all stops before later cells after an error")

    edit(3, "import time\nprint('old source', flush=True)\ntime.sleep(0.5)\n99")
    select(3)
    notebook.run()
    wait(function()
        local item = state.doc.data.cells[3].outputs[1]
        return item and item.text and item.text:find("old source", 1, true)
    end, "stale-output test did not begin")
    edit(3, "7")
    idle()
    assert(#state.doc.data.cells[3].outputs == 0, "late output must not attach to edited source")
    select(3)
    notebook.run()
    idle()
    assert(result(3) == "7", "execution recovers after errors and source changes")

    edit(
        3,
        [[import threading, contextvars
from IPython.display import display
late_gate = threading.Event()
late_finished = threading.Event()
def later():
    late_gate.wait()
    print('background stream', flush=True)
    display({'background': True})
    late_finished.set()
threading.Thread(target=contextvars.copy_context().run, args=(later,), daemon=True).start()]]
    )
    select(3)
    notebook.run()
    idle()
    local background_cell = state.doc.data.cells[3]
    assert(#background_cell.outputs == 0, "thread is waiting after cell completion")
    notebook.cell_action("move", { direction = -1 })
    edit(3, "late_gate.set()\nassert late_finished.wait(5)\nimport time\ntime.sleep(0.1)")
    select(3)
    notebook.run()
    idle()
    wait(function()
        return #background_cell.outputs >= 2
    end, "background stream and rich display must reach their originating moved cell")
    assert(background_cell.outputs[1].text:find("background stream", 1, true))
    assert(background_cell.outputs[2].data["text/plain"]:find("background", 1, true))
    assert(#state.doc.data.cells[3].outputs == 0, "late output must not leak into the executing cell")
    notebook.save()
    local late_saved = require("notebook.document").load(path)
    assert(late_saved.data.cells[2].outputs[1].text:find("background stream", 1, true))

    local previous_worker = state.worker
    notebook.stop()
    local old_select = vim.ui.select
    vim.ui.select = function(choices, opts, choose)
        local project = assert(vim.iter(choices):find(function(item)
            return item.python == selected_python
        end))
        assert(opts.format_item(project):find(selected_python, 1, true))
        choose(project)
    end
    notebook.pick_kernel()
    idle()
    vim.ui.select = old_select
    assert(state.worker ~= previous_worker and state.kernel_python == selected_python)
    local worker, kernel_pid = state.worker, state.kernel_pid
    api.nvim_buf_delete(buf, { force = true })
    wait(function()
        return vim.fn.jobwait({ worker.job }, 0)[1] ~= -1
    end, "bridge did not exit when notebook closed")
    assert(not vim.uv.kill(kernel_pid, 0), "closing the notebook must stop its owned kernel")
end, debug.traceback)
require("notebook.kernel").stop_all()
vim.fn.delete(temp, "rf")
assert(ok, err)
print "PASS: independent Jupyter execution, shared state, cell edits, rich outputs, interrupt, restart, save, and process cleanup"
