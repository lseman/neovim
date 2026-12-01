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
| `editor/` | Editing, save-time trimming, cursor restore, clipboard selection, formatting, roots, mappings/reload, LSP actions/capabilities/file operations, tools/install planning, content resource guards/recovery, sessions/concurrency, cached statusline, tab buffers/pickers, terminal lifecycle, and appearance |
| `features/` | Dashboard, cheatsheet, snippets, Python execution, project/source context,  explorer sidebar and drag and drop, automatic workspace restore, and Oil Git status |
| `plugins/` | Complete Lazy specification graph, plugin directory imports, and the pinned Blink capability contract |
| `theme-picker/` | Selection, persistence, preview/cancellation, background palette sampling, disk caches, invalidation, and process races |
| `notebook/` | Independent notebook metadata round-trips, output reduction, safe source fences, image extraction, and external-write protection |
| `integration/` | Real startup/reload, completion triggers, Harpoon, and independent Jupyter smoke tests |

Run an individual test by its path, for example:

```sh
nvim --headless -u NONE -i NONE -l tests/editor/lsp-actions.lua
nvim --headless -u NONE -i NONE -l tests/plugins/manifests.lua
nvim --headless -u NONE -i NONE -l tests/notebook/model.lua
```

The LSP tests use mock clients with real buffers, windows, commands, and events. They cover capability unions, dynamic registration/removal, rapid reattachment, user mapping preservation, UTF-16 rename positions, stale responses, and signature triggers. Notebook model checks do not launch Jupyter.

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
their placements. Set `NOTEBOOK_TEST_VENV=/path/to/.venv` for the kernel smoke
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
