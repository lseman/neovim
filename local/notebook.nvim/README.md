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
with Tree-sitter and renders inline math using `latex2text`. Display equations
(`$$…$$`, `\[ … \]`, and LaTeX outputs) use cached images through
Snacks, with Tectonic or pdfLaTeX and ImageMagick. Without those tools, the
original equation text stays readable. `Snacks.image` displays
cached PNG/JPEG outputs and attachments when supported by the terminal. The
notebook supplies explicit image placements rather than relying on Markdown
image discovery. Cell bodies are cached and invalidated when their source or outputs change.
Status changes reuse those bodies; image decoding and hashing are skipped for
unchanged images, including images in a cell that continues printing. Cursor movement does not update image placements.
Buffer updates patch only changed lines, so images and other
unchanged cells retain their anchors. Inline display needs a terminal with
Kitty graphics placeholders (such as Ghostty or Kitty), plus ImageMagick for
conversion. Other supported terminals can use a floating preview. Run
`:NotebookImage` (Space `moi`) to open the nearest image in a larger window;
`:NotebookInfo` reports the current image mode.
Streaming text handles carriage returns, backspaces, erase-line controls, and
ANSI foreground/background colors without changing the saved output bytes.
Visible stream lines are limited while full output remains in the notebook.
Plain text, tracebacks, Markdown, LaTeX, and JSON outputs are supported. Saved
HTML tables (including pandas DataFrames, MultiIndex tables, and Styler output) render as aligned Markdown tables. Other HTML falls back to text or
source. Table values and headers are rendered; browser CSS styling is not
reproduced. Full browser HTML, JavaScript, and interactive widgets are not
implemented.

## Edit and save

Press Enter in the rendered view, or run `:NotebookEditCell` (Space `ce`). Its source opens in
a split with the appropriate filetype. `:write` applies edits to the notebook
model and clears that code cell's old outputs. Then `:NotebookSave` writes the
notebook file, including new execution outputs. `:write` from the rendered view
also saves the notebook. F5/F6 retain their existing save-first behavior.
Shift+Enter applies the current source editor, runs its code cell, and advances
to the next cell. In Markdown/raw cells it advances without starting a kernel;
at the last cell it stays there. Completion never steals focus back from the
next cell. `:NotebookApplyEdits` applies all open cell editors without writing
the notebook file.

Cell IDs, metadata, attachments, and unknown notebook fields are retained.
Saves stage a replacement file, check for external changes, and rename it into
place. An external change blocks saving; it is never automatically merged.
Notebook format 4 is supported. Normally opened `.ipynb` buffers remain eligible
for workspace sessions;
separate `:NotebookOpen` views and cell editors are not managed by workspace
sessions. Notebook recovery restores their drafts and last editing position when
the original file is reopened. Kernels are never restored automatically.

## Cell actions and undo

Space `m?` opens a searchable notebook action picker using the configured
`vim.ui.select`. It shows available actions and their shortcuts, including
applying source edits, running code, cell operations, output controls, and
kernel actions. Space `mct` opens just the cell-type choices.

Insert code cells above/below with Space `mca`/`mcb`; duplicate with `mcD`, delete
with `mcd`, move up/down with `mck`/`mcj`, split at the source cursor with `mcs`,
and merge with the next cell with `mcm`. Merge requires the same cell type.
New and duplicated cells receive unique IDs; moves retain IDs and outputs.
Split/merge and code-type conversions clear affected code outputs. Metadata is
retained; merging combines metadata and tags with the first cell's values taking
precedence on conflicts. Conflicting attachment names must be renamed first.

Use `u`/Ctrl-R in the rendered view, Space `mu`/`mU`, or
`:NotebookUndo`/`:NotebookRedo` for notebook history. Source editors keep native
text undo. Notebook history includes applied source edits, cell operations,
and output clearing, up to 100 changes in the current view. Reloading resets this
history. Undo changes notebook data; it does not rewind kernel variables or code
side effects. History remains available across `:NotebookSave`, and undo/redo
correctly tracks whether the model differs from the last saved file.

Apply open source edits before structural changes or history navigation.
Reordering, deleting, and changing cell types wait until execution is idle.
Open editors follow their cell when it moves; an editor for a removed cell is
closed after its changes have been applied. Other windows keep their selected
cell when the document layout changes.

## Recovery and saved view state

Recovery is enabled by default. Changes to the notebook model and unapplied
cell-editor text are checkpointed locally after a short delay (one second by
default), and flushed on normal close/exit. Checkpoints live under
`stdpath("state")/notebook.nvim`, outside the notebook file and Git checkout.
Files are private and atomically published. Each editing session owns its own
checkpoint, so simultaneous Neovim instances do not overwrite one another's
drafts. Unchanged notebook snapshots are reused while typing.

Reopening an unchanged notebook restores a single inactive draft automatically.
Recovered source-editor text remains unapplied and modified; use `:write`,
Shift+Enter, or `:NotebookApplyEdits` before saving. Recovery never starts a
kernel, restores a kernel namespace, or runs notebook code. Saving retires the
recovery checkpoint after the notebook file has been written successfully.

Cursor position, the last source-editor position, collapsed/expanded outputs,
and logical section folds also persist across reopenings. Notebook history
starts at the recovered model; the previous process's undo stack is not restored.

If the notebook changed on disk or several drafts exist, use `:NotebookRecover`
to select a draft. Conflicts open a read-only comparison instead of replacing
current work. `:NotebookRecoveryDiff` opens the comparison directly, and
`:NotebookRecoveryExport [path]` saves the selected draft, including unapplied
cell text, to a separate notebook. Existing files are never overwritten by export.
`:NotebookRecoveryDiscard` removes the selected inactive recovery draft. Drafts
belonging to another live Neovim process are left alone.

Use `:NotebookReload` to reload a clean notebook, or `:NotebookReload!` to
explicitly discard current model/source changes and their checkpoint. The bang
variant does not resurrect the discarded draft. Normal recovery protection
otherwise retains unsaved work when the notebook view is closed.

Set `recovery = false` to disable checkpoint and view persistence, or
`recovery_auto = false` to keep recovery manual while retaining saved view state.

## Outline and section folds

Space `mn` or `:NotebookOutline` opens a searchable outline of Markdown headings
and cell previews. Markdown headings inside fenced examples and display math are
ignored. Jumping reveals the selected cell even inside a folded section.
`:NotebookOutline headings`, `:NotebookOutline errors`, and
`:NotebookOutline running` filter the list. Error navigation also reveals hidden
error output; saved tracebacks can be found without starting a kernel.

`:NotebookFoldSection` closes the current Markdown section, including its
following code cells and nested headings. `:NotebookUnfoldSection` opens it.
These actions are also available from Space `m?`. Section folds use native Vim
folds and work with the usual fold commands. Separate windows keep their own
folds while outputs grow. Saved view state restores the last viewed section
folds; fold options are restored when leaving the notebook window.

## Outputs and tables

Space `moo` toggles the current cell's output. `:NotebookOutputToggle!` toggles
all cell outputs. Collapse and expansion are temporary view preferences: they
preserve output data and do not mark the notebook as modified.

Space `moe` toggles full output instead of the default line/table limits.
`:NotebookOutputExpand` explicitly expands the current cell;
`:NotebookOutputLimit` restores the limits. Long-output notices name the expand
command. Space `moc` (`:NotebookOutputClear`) removes the current cell's outputs
and execution count; save the notebook to persist that change.

Space `mot` (`:NotebookTable`) opens a read-only table snapshot in a split with
wrapping disabled. Use normal vertical navigation and `zH`/`zL` to scroll wide
tables horizontally; `q` closes the split. If a cell has multiple tables, place
the cursor in one to inspect it, choose from the picker, or use
`:NotebookTable 2` to inspect its second table. Tables can also be inspected
while the cell's output is collapsed. The inspector closes when its notebook is
closed or reloaded.

Inline tables default to 20 rows, 8 columns, and 24 display cells per value.
The full view includes every row and column present in the saved HTML. Pandas
may already have omitted data before producing its HTML; viewing a notebook
cannot recover those omitted values. Rendering tables needs no running kernel
or pandas installation.

## Run code

Execution needs Python 3.10+ with `jupyter-client`, plus an installed Jupyter
kernelspec. For Python execution, install `ipykernel` as well:

```sh
python -m pip install -r /path/to/notebook.nvim/python/requirements.txt
```

The bundled config uses the dedicated `notebook-python` interpreter when
available. Standalone use accepts any interpreter through `setup({ python =
"/path/to/python" })`; that interpreter only needs `jupyter-client`.

In the bundled configuration, `:NotebookSetup` checks the dedicated runtime and
offers to install missing dependencies. The first run or kernel selection also
checks dependencies and prompts when setup is needed. Installation uses uv when
available, with Python venv/pip as a fallback. Project environments get a separate
prompt before installing `ipykernel`. Declining leaves the notebook unexecuted;
after setup, run the cell again. No packages are installed just by opening a file.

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
| `NotebookVariables` | Inspect up to 500 public variables in an idle IPython kernel. Shows types, scalar previews, NumPy and pandas shapes, and up to 20 DataFrame column names. Select a name to copy it. |
| `NotebookHistory` | See the last 50 executions with status, duration and a source preview. Select to jump to a surviving cell. History stays in memory until reload or close. |
| `NotebookRunAll` | Queue nonempty code cells in document order; stop on error |
| `NotebookRunAbove` | Run code cells before the selected cell |
| `NotebookRunBelow` | Run code cells from the selected cell through the end |
| `NotebookRunAdvance` | Apply the current editor, run its code, and advance |
| `NotebookActions` | Search currently available notebook actions |
| `NotebookOutline [filter]` | Search cells/headings; filters: all, headings, errors, running |
| `NotebookFoldSection` / `NotebookUnfoldSection` | Close/open the current logical section |
| `NotebookRecover` / `NotebookRecoveryDiff` | Restore or compare an inactive recovery draft |
| `NotebookRecoveryExport [path]` | Export the selected draft to a new notebook |
| `NotebookRecoveryDiscard` | Remove the selected inactive recovery draft |
| `NotebookReload[!]` | Reload; bang explicitly discards current changes and drafts |
| `NotebookApplyEdits` | Apply all open cell editors to the model |
| `NotebookCellAdd [above\|below] [type]` | Insert a code, markdown, or raw cell (default: code below) |
| `NotebookCellDelete` / `NotebookCellDuplicate` | Delete or duplicate the selected cell |
| `NotebookCellMove up\|down` | Move the selected cell |
| `NotebookCellSplit` / `NotebookCellMerge` | Split at the source cursor / merge with the next cell |
| `NotebookCellType [type]` | Convert cell type, or open the type picker |
| `NotebookUndo` / `NotebookRedo` | Undo or redo a notebook edit |
| `NotebookKernel [name]` | Start the notebook's kernelspec or a named kernel |
| `NotebookInterrupt` | Interrupt execution and cancel queued cells |
| `NotebookRestart` | Restart the kernel, cancel the queue, and clear its namespace |
| `NotebookStop` | Shut down the notebook's owned kernel |
| `NotebookInfo` | Show the kernel/bridge interpreters and image-display mode |
| `NotebookImage` | Open the nearest image in a floating viewer |
| `NotebookOutputToggle[!]` | Toggle current/all cell outputs |
| `NotebookOutputExpand` / `NotebookOutputLimit` | Expand output or restore preview limits |
| `NotebookOutputClear` | Clear the current cell's saved outputs and execution count |
| `NotebookTable [number]` | Inspect a full saved HTML table |
| `NotebookNext` / `NotebookPrevious` | Navigate cells |

The selected cell has a gutter marker and highlighted header. Running cells have
a separate marker and elapsed seconds; waiting cells show their queue position.
Finished cells retain their duration, and errors have a distinct marker. Editing
code marks it for rerun and conservatively labels later saved results as
"possibly stale"; this is an order-based hint, not dependency analysis. A kernel
restart marks results from the previous kernel for rerun. These indicators live
in the view and are not saved as notebook metadata.

The fixed cell number identifies its position. The separate “execution #” label
is Jupyter's per-kernel execution count and increases on each run.

Each notebook owns one kernel. Its cwd is the notebook's directory. Matplotlib uses an inline backend so figures arrive as notebook MIME outputs.

Repeated run commands keep at most one pending execution per cell. A running cell
may have one rerun queued without losing its running indicator. If dependency
setup defers execution, Shift+Enter stays on the current cell. `:NotebookInfo`
shows failed startup/runtime state and the last kernel error until a new kernel starts.
Streams, results, errors, display updates, and deferred output clearing update the
notebook model. Completion waits for both the execution reply and IOPub idle;
errors reported only in the reply also stop queued execution. Output bursts are
drained in bounded batches so command polling does not throttle each message.
Editing a running cell discards subsequent results for its old
source. Closing the notebook buffer or leaving Neovim shuts down its kernel.
Output from background threads and asynchronous tasks continues to update the
originating cell after execution finishes, including while another cell runs.
This requires the kernel to retain the originating request ID. Messages with no
known execution parent are ignored. A kernel may instead label plain-thread
output with its latest request; the frontend cannot infer the original cell in
that case. On modern IPykernel, preserve the execution context when starting a
thread with `threading.Thread(target=contextvars.copy_context().run,
args=(worker,), daemon=True).start()` (after importing `contextvars`).
Moving a cell preserves this association;
rerunning, applying source edits, clearing output, deleting the cell, reloading,
or restarting/stopping its kernel invalidates it. Late output is saved and
checkpointed normally, and never changes which cell has focus.
Interactive `input()` prompts and remote kernel attachment are not supported yet.

## Buffer-local shortcuts

| Keys | Action |
| --- | --- |
| `[c` / `]c` | Previous/next cell, with counts |
| Enter (view) / Space `ce` | Edit cell |
| Shift+Enter | Apply current source, run code, and advance |
| Space `m?` | Notebook action picker |
| Space `mn` | Search notebook outline |
| Space `mca` / `mcb` | Insert cell above/below |
| Space `mcd` / `mcD` | Delete/duplicate cell |
| Space `mck` / `mcj` | Move cell up/down |
| Space `mcs` / `mcm` / `mct` | Split/merge/change type |
| Space `mu` / `mU` | Undo/redo notebook edit |
| `u` / Ctrl-R (view) | Undo/redo notebook edit |
| Space `mr` / `ma` | Run current/all cells |
| Space `mki` / `mkx` / `mkr` / `mks` | Start/interrupt/restart/stop kernel |
| Space `moi` | Larger image preview |
| Space `moo` / `moe` | Toggle output visibility / full output |
| Space `mot` / `moc` | Inspect a table / clear cell output |
| F5 / F6 | Run current/all cells |
| F7 / F8 | Next/previous cell |

Function keys keep their existing meanings in notebook views. Other buffers'
bindings and clipboard mappings are untouched. Enter and native notebook undo
apply only to rendered views; source editors keep their normal Enter and text
undo behavior. The leader shortcuts apply to notebook views and cell editors.

## Python code intelligence

In this configuration, Python cell editors use ty for Blink completion
and diagnostics. Space `mg` jumps to a definition, including definitions in
other cells. Press `K` for hover documentation. Blink also offers live kernel
completions when the kernel is idle, and hover tries runtime documentation first.
Static analysis remains available when runtime queries time out or the kernel
is busy. Analysis includes unapplied edits and follows notebook document
order. It uses the project's Python interpreter. Runtime execution order,
IPython magics, and kernel-injected names are outside the static model.

Use Space `mkp` or `:NotebookKernelPick` to choose an installed kernelspec or
the project's Python environment. The picker shows each launch executable and
checks for `ipykernel` before switching to standard Python kernels. Selecting a
different kernel replaces the current runtime session.

## Standalone setup

Put this directory on `runtimepath`, then call:

```lua
require("notebook").setup({
    python = "/path/to/python",
    auto_open = true, -- Register *.ipynb BufReadCmd (disable competing readers).
    max_file_bytes = 32 * 1024 * 1024,
    max_output_lines = 200, -- Visible lines per text output; full data is retained.
    max_table_rows = 20,
    max_table_columns = 8,
    max_table_cell_width = 24,
    kernel_timeout = 30,
    recovery = true,
    recovery_auto = true,
    recovery_delay = 1000, -- Milliseconds; draft text does not rewrite unchanged outputs.
    -- recovery_dir = "/path/to/private/recovery",
    recovery_max_bytes = 128 * 1024 * 1024, -- Per checkpoint/model file.
    images = true,
    math = true, -- Render display equations through the image adapter.
    image_max_width = 80,
    image_max_height = 30,
})
```

The view uses the `notebook` filetype with the Markdown Tree-sitter language.
Include `notebook` in `render-markdown.nvim`'s `file_types` and `ft` list when
using it outside this config. Without the optional Markdown/image renderers the
view remains readable as Markdown and syntax-fenced source. For math decoration, install `pylatexenc`
and make its `latex2text` command available on PATH. When using display-math images,
set `overrides.filetype.notebook.latex.block = false` in render-markdown to avoid
duplicate block decorations; inline math can stay enabled.

## Validation

From this configuration's root:

```sh
nvim --headless -u NONE -i NONE -l tests/notebook/model.lua
nvim --headless -u NONE -i NONE -l tests/notebook/bridge.lua
nvim --headless -u NONE -i NONE -l tests/notebook/streaming.lua
nvim --headless -u NONE -i NONE -l tests/notebook/recovery.lua
nvim --headless -u NONE -i NONE -l tests/notebook/outline.lua
nvim --headless -u NONE -i NONE -l tests/notebook/math.lua
nvim --headless -u NONE -i NONE -l tests/benchmarks/notebook.lua
NOTEBOOK_PYTHON=/path/to/python tests/run --notebook
tests/run --startup
```

The model check covers metadata preservation, output messages, images, source
fences, and external-edit protection. The kernel smoke test starts a real
kernel and checks shared state, edited cells, rich output, interruption,
restart, saving, and process cleanup. Startup checks exercise the actual Lazy
command and Markdown renderer integration. The additional notebook checks cover
cell-cache invalidation, ANSI/progress output, real equation conversion when the
tools are available, and stable image anchors. The benchmark compares forced
cell-body rebuilding with cached status updates and single-cell output updates
on a synthetic 1,000-cell notebook. Projection measurements exclude buffer
diffing and terminal draw time; a separate measurement includes buffer patching.

Format references: [Jupyter notebooks](https://nbformat.readthedocs.io/en/latest/format_description.html)
and [kernel messages](https://jupyter-client.readthedocs.io/en/stable/messaging.html).
