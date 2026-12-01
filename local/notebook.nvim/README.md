# notebook.nvim

A local Neovim 0.12+ plugin for viewing, editing, and executing Jupyter notebooks.
It reads `.ipynb` JSON directly and runs code through its own Jupyter kernel
bridge. It does not use Molten, Magma, Jupytext, `pynvim`, or remote plugins.

## Open a notebook

```vim
:NotebookOpen /path/to/notebook.ipynb
```

The view shows Markdown cells, fenced code cells, and saved outputs. Opening a
notebook never starts a kernel or runs code. This config opens `.ipynb` files
with this reader automatically, without Jupytext conversion or Quarto.
`:NotebookOpen` also provides a separate rendered view on demand.

In this configuration, `render-markdown.nvim` decorates Markdown and code blocks
with Tree-sitter, and renders math using `latex2text`. `Snacks.image` displays
cached PNG/JPEG outputs and attachments when supported by the terminal. The
notebook supplies explicit image placements rather than relying on Markdown
image discovery. Buffer updates patch only changed lines, so images and other
unchanged cells retain their anchors. Inline display needs a terminal with
Kitty graphics placeholders (such as Ghostty or Kitty), plus ImageMagick for
conversion. Other supported terminals can use a floating preview. Run
`:NotebookImage` (Space `moi`) to open the nearest image in a larger window;
`:NotebookInfo` reports the current image mode.
Plain text, tracebacks, Markdown, LaTeX, and JSON outputs are supported. HTML
falls back to source when no text representation is available. Full browser
HTML, JavaScript, and interactive widgets are not implemented.

## Edit and save

Move into a cell and run `:NotebookEditCell` (Space `ce`). Its source opens in
a split with the appropriate filetype. `:write` applies edits to the notebook
model and clears that code cell's old outputs. Then `:NotebookSave` writes the
notebook file, including new execution outputs. `:write` from the rendered view
also saves the notebook. Save cell edits before executing or saving the document.

Cell IDs, metadata, attachments, and unknown notebook fields are retained.
Saves stage a replacement file, check for external changes, and rename it into
place. An external change blocks saving; it is never automatically merged.
Notebook format 4 is supported. This version edits existing cells; adding,
deleting, and moving cells is not implemented yet. Normally opened `.ipynb` buffers remain eligible for workspace sessions;
separate `:NotebookOpen` views and cell editors are not restored. Kernels are
never restored automatically.

## Run code

Execution needs Python 3.10+ with `jupyter-client`, plus an installed Jupyter
kernelspec. For Python execution, install `ipykernel` as well:

```sh
python -m pip install -r /path/to/notebook.nvim/python/requirements.txt
```

The bundled config uses the dedicated `notebook-python` interpreter when
available. Standalone use accepts any interpreter through `setup({ python =
"/path/to/python" })`; that interpreter only needs `jupyter-client`.

The bridge interpreter and execution interpreter are separate. For Python
notebooks, the nearest project `.venv`, `venv`, `.env`, or `env` is selected
automatically and must contain `ipykernel` plus the packages used by the
notebook. `:NotebookInfo` shows the actual kernel interpreter. Without a project
environment, the notebook's kernelspec supplies the interpreter. An explicitly
named `:NotebookKernel name` bypasses automatic project selection. Set
`kernel_python = false` to disable discovery, or supply an executable path or a
function of the notebook path to customize it.

Install project kernels with `python -m ipykernel install --user --name my-env`,
then select one with `:NotebookKernel my-env` before running cells. Stop an
existing kernel before selecting another.

| Command | Action |
| --- | --- |
| `NotebookRun` | Run the current code cell; starts its kernel on first use |
| `NotebookRunAll` | Queue nonempty code cells in document order; stop on error |
| `NotebookKernel [name]` | Start the notebook's kernelspec or a named kernel |
| `NotebookInterrupt` | Interrupt execution and cancel queued cells |
| `NotebookRestart` | Restart the kernel, cancel the queue, and clear its namespace |
| `NotebookStop` | Shut down the notebook's owned kernel |
| `NotebookInfo` | Show the kernel/bridge interpreters and image-display mode |
| `NotebookImage` | Open the nearest image in a floating viewer |
| `NotebookNext` / `NotebookPrevious` | Navigate cells |

The fixed cell number identifies its position. The separate “execution #” label
is Jupyter's per-kernel execution count and increases on each run.

Each notebook owns one kernel. Its cwd is the notebook's directory. Matplotlib uses an inline backend so figures arrive as notebook MIME outputs.
Streams, results, errors, display updates, and deferred output clearing update the
notebook model. Editing a running cell discards subsequent results for its old
source. Closing the notebook buffer or leaving Neovim shuts down its kernel.
Interactive `input()` prompts are disabled; remote kernel attachment and
background output arriving after a cell finishes are not supported yet.

## Buffer-local shortcuts

| Keys | Action |
| --- | --- |
| `[c` / `]c` | Previous/next cell, with counts |
| Space `ce` | Edit cell |
| Space `mr` / `ma` | Run current/all cells |
| Space `mki` / `mkx` / `mkr` / `mks` | Start/interrupt/restart/stop kernel |
| Space `moi` | Larger image preview |
| F5 / F6 | Run current/all cells |
| F7 / F8 | Next/previous cell |

Function keys keep their existing meanings in notebook views. Other buffers'
bindings are untouched. These shortcuts apply to rendered views and their cell editors.

## Standalone setup

Put this directory on `runtimepath`, then call:

```lua
require("notebook").setup({
    python = "/path/to/python",
    auto_open = true, -- Register *.ipynb BufReadCmd (disable competing readers).
    max_file_bytes = 32 * 1024 * 1024,
    max_output_lines = 200, -- Visible lines per text output; full data is retained.
    kernel_timeout = 30,
    images = true,
    image_max_width = 80,
    image_max_height = 30,
})
```

The view uses the `notebook` filetype with the Markdown Tree-sitter language.
Include `notebook` in `render-markdown.nvim`'s `file_types` and `ft` list when
using it outside this config. Without the optional Markdown/image renderers the
view remains readable as Markdown and syntax-fenced source. For math decoration, install `pylatexenc`
and make its `latex2text` command available on PATH.

## Validation

From this configuration's root:

```sh
nvim --headless -u NONE -i NONE -l tests/notebook/model.lua
NOTEBOOK_PYTHON=/path/to/python tests/run --notebook
tests/run --startup
```

The model check covers metadata preservation, output messages, images, source
fences, and external-edit protection. The kernel smoke test starts a real
kernel and checks shared state, edited cells, rich output, interruption,
restart, saving, and process cleanup. Startup checks exercise the actual Lazy
command and Markdown renderer integration.

Format references: [Jupyter notebooks](https://nbformat.readthedocs.io/en/latest/format_description.html)
and [kernel messages](https://jupyter-client.readthedocs.io/en/stable/messaging.html).
