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
                "import sys, os\nassert sys.executable == "
                    .. vim.json.encode(selected_python)
                    .. "\nassert os.environ['VIRTUAL_ENV'] == "
                    .. vim.json.encode(temp .. "/.venv")
                    .. (vim.env.NOTEBOOK_TEST_VENV and "\nimport numpy as np\nassert np.arange(3).sum() == 3" or "")
                    .. "\nvalue = 40\nprint('hello from kernel')"
            ),
            cell("result", "value + 2"),
        },
    }),
}, path)
notebook.setup({ python = python })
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
    assert(state.doc.data.cells[2].outputs[1].text:find("hello from kernel", 1, true))
    assert(result(3) == "42", vim.inspect(state.doc.data.cells[3].outputs))
    assert(state.doc.data.cells[3].execution_count == 2)
    assert(state.kernel_python == selected_python, "the project venv, rather than the bridge interpreter, runs code")
    local pid = state.kernel_pid
    assert(type(pid) == "number", "kernel process identity is available")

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
