Run checks from the configuration root:

```sh
stylua --check .
tests/run
tests/run --startup
NOTEBOOK_PYTHON=/path/to/python tests/run --notebook
```

`tests/run` executes each regression test in a separate headless Neovim process. State and caches use disposable directories; installed plugins remain in the normal data directory. The startup check also links the checkout into a disposable config directory. Set `NVIM` to choose another Neovim binary. The checks need Neovim 0.12+, Git, Python 3, `/bin/sh`, and the locked test plugins.

| Directory | Coverage |
| --- | --- |
| `editor/` | Editing, save-time trimming, cursor restore, clipboard selection, formatting, roots, mappings/reload, LSP actions/capabilities/file operations, tools/install planning, content resource guards/recovery, sessions/concurrency, cached statusline, tab buffers/pickers, terminal lifecycle, project tasks/cancellation/quickfix paths, and appearance |
| `features/` | Dashboard, cheatsheet, snippets, Python execution, project/source context,  asynchronous notebook dependency checks, explorer sidebar and drag and drop, automatic workspace restore, and Oil Git status |
| `plugins/` | Complete Lazy specification graph, plugin directory imports, and the pinned Blink capability contract |
| `theme-picker/` | Selection, persistence, preview/cancellation, background palette sampling, disk caches, invalidation, and process races |
| `notebook/` | Independent notebook metadata round-trips, output reduction, safe source fences, image extraction, cancellation during kernel startup, and external-write protection |
| `integration/` | Real startup/reload, completion triggers, Harpoon, and independent Jupyter smoke tests |

Run an individual test by its path, for example:

```sh
nvim --headless -u NONE -i NONE -l tests/editor/lsp-actions.lua
nvim --headless -u NONE -i NONE -l tests/plugins/manifests.lua
nvim --headless -u NONE -i NONE -l tests/notebook/model.lua
```

With ty and Ruff installed via Mason or on PATH, run the live Python checks.
The file test creates an isolated venv with a local type stub. The notebook
test checks cross-cell analysis and unsaved completions without running a kernel.

```sh
nvim --headless -u NONE -i NONE -l tests/integration/python-lsp.lua
nvim --headless -u NONE -i NONE -l tests/integration/notebook-intelligence.lua
```

With GDB 14+ and a C++ compiler, check native debugging:

```sh
nvim --headless -u NONE -i NONE -l tests/integration/debug-native.lua
```

The editor LSP tests use mock clients with real buffers, windows, commands, and events. They cover capability unions, dynamic registration/removal, rapid reattachment, user mapping preservation, UTF-16 rename positions, stale responses, and signature triggers. Notebook model checks do not launch Jupyter.

The session tests save and restore in fresh Neovim processes. They cover tabs, splits, hidden/shared buffers, root overrides, dirty-buffer protection, simultaneous writers, failed publication, staging cleanup, and legacy sidecar restoration. Python/project checks run real local shell jobs in temporary environments and verify environment isolation, literal quoting, history/repeat, and interpreter selection.

File-operation checks use real Oil/Snacks hooks with mock LSP clients and native workspace edits. Tool installation checks mock Mason and never download tools. Buffer-policy checks cover content limits, option restoration across buffer switches/splits, hidden-buffer recovery, converted notebooks, and LSP recovery. Folding checks exercise the Tree-sitter threshold and LSP fallback; health checks run the native command and verify project-local/Mason availability against the tool inventory.

The dashboard and tab-picker checks require Snacks; formatting checks require Conform; statusline/tabline checks require Lualine. The completion contract check requires Blink and blink.lib; the editor-action check requires Treesitter Context. None of the regression checks install plugins or parsers, launch language servers, or contact a Git remote. Oil checks create only temporary local repositories.

`tests/run --startup` needs the complete locked plugin graph. It checks first-file startup, FilePost, repeated reload, preserved state, commands, snippet setup, and completion through both InsertEnter and CmdlineEnter. The harness disables parser/tool provisioning and language-server processes, captures startup errors, and returns a failing exit status when assertions fail.

CI provisions the full graph using `tests/integration/install-plugins.lua` with an isolated `XDG_DATA_HOME`. The installer refuses to modify existing plugins at other revisions. CI then runs regressions, startup checks, and the independent notebook kernel smoke test on pushes and pull requests.

The independent notebook smoke test (`tests/run --notebook`) needs a Python
interpreter with `jupyter-client` and an installed kernel. `NOTEBOOK_PYTHON`
defaults to `stdpath("data")/notebook-python/bin/python` (with the previous `python-host` environment as a fallback), and
`NOTEBOOK_KERNEL` defaults to `python3`. It does not load Molten or use pynvim.
It checks project-environment selection, actual cell execution, retained variables, cell edits, rich output,
interrupt/restart, error queues, stale output, saving, and kernel cleanup. CI
reuses its provisioned Python environment and `nvim-smoke` kernel. Startup also
checks `:NotebookOpen`, direct `.ipynb` reads, and renderer attachment without execution.
The image regression uses the real Snacks conversion/placement implementation,
emulating only terminal capabilities and capturing graphics requests. It checks
inline grids remain stable across status updates and that cleared outputs remove
their placements, and that cursor motion does not update unchanged images.
Notebook checks also cover cell-cache invalidation, streaming controls and colors,
and actual display-equation conversion when Tectonic/pdfLaTeX and ImageMagick are installed.
Run `nvim --headless -u NONE -i NONE -l tests/benchmarks/notebook.lua` for the
1,000-cell rendering benchmark; timings include projection assembly and exclude
terminal drawing; the separate buffer-patch measurement includes diffing. Set `NOTEBOOK_TEST_VENV=/path/to/.venv` for the kernel smoke
test to also check NumPy imports and Matplotlib PNG output in that environment.

Refresh that Python lockfile with:

```sh
uv pip compile --python-version 3.12 --generate-hashes tests/integration/requirements.in -o tests/integration/requirements.txt
```

Check real Harpoon persistence/navigation with installed Harpoon and Plenary:

```sh
nvim --headless -u NONE -i NONE -l tests/integration/harpoon-root.lua
```

StyLua uses the shared LuaJIT configuration. If installing it through Cargo, use `cargo install stylua --locked --version 2.3.1 --features luajit`.

Notebook output/table checks also cover temporary collapse/expansion, preservation
of data and cursors in multiple windows, independent output clearing and saving,
full read-only table inspection, and inspector cleanup. HTML table fixtures
include deterministic pandas 3.1.2 MultiIndex and Styler output; these tests do
not require pandas. The kernel and startup checks exercise live HTML display,
real image restoration after output expansion, and table inspection with the
complete configuration loaded.

Cell workflow regressions cover transaction history, stable editor identity after
moves and undo, unique cell IDs, split/merge/type conversion, guarded dirty
editors, contextual action selection, empty notebooks, and modified-state
restoration across saves. Execution-status tests check timer cleanup, queue
positions, cell decorations, and stale-result hints. The real-kernel smoke test
also checks applying an unsaved editor with run-and-advance, focus preservation,
structural guards during execution, and display-ID updates after moving a cell.
It also releases a real background thread after its cell finishes, verifies
stream/rich output routing while another cell runs, and saves the late output.
Bridge regressions cover late-output invalidation on rerun, edit, clear, and
delete, and verify that forgetting stale output cannot stall active execution.
Startup checks exercise the source Shift+Enter mapping, action picker, notebook
undo, and editor rebinding after a native reload with the full config loaded.

Recovery regressions spawn isolated Neovim processes, wait for automatic draft
checkpoints, then kill the producer to simulate a crash. They verify model and
unapplied-editor recovery, cursor/output/section preferences, no kernel startup,
private permissions, exclusion of live writers, save/explicit-discard cleanup,
immutable snapshot reuse while typing, external-change comparisons, and safe
exports. All files and checkpoints stay under temporary test directories.
Outline tests cover fenced/math examples, setext headings, saved errors, running
filters, jumps into folded cells, per-window folds during output growth, and
restoring ordinary-buffer fold options. Startup checks cover the actual config's
fold policy alongside notebook-owned section folds.
