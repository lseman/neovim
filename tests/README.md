Run checks from the configuration root:

```sh
stylua --check .
tests/run
tests/run --startup
MOLTEN_PYTHON=/path/to/python MOLTEN_KERNEL=python3 tests/run --molten
```

`tests/run` executes each regression test in a separate headless Neovim process. State and caches use disposable directories; installed plugins remain in the normal data directory. The startup check also links the checkout into a disposable config directory. Set `NVIM` to choose another Neovim binary. The checks need Neovim 0.12+, Git, Python 3, `/bin/sh`, and the locked test plugins.

| Directory | Coverage |
| --- | --- |
| `editor/` | Editing, save-time trimming, cursor restore, clipboard selection, formatting, roots, mappings/reload, LSP actions/capabilities/file operations, tools/install planning, content resource guards/recovery, sessions/concurrency, cached statusline, tab buffers/pickers, terminal lifecycle, and appearance |
| `features/` | Dashboard, cheatsheet, snippets, Python execution, project/source context, notebooks/kernels/progress, preview lifecycle, explorer sidebar and drag and drop, automatic workspace restore, and Oil Git status |
| `plugins/` | Complete Lazy specification graph, plugin directory imports, and the pinned Blink capability contract |
| `theme-picker/` | Selection, persistence, preview/cancellation, background palette sampling, disk caches, invalidation, and process races |
| `integration/` | Real startup/reload, completion triggers, Harpoon, and Molten/Jupyter smoke tests plus their provisioning harnesses |

Run an individual test by its path, for example:

```sh
nvim --headless -u NONE -i NONE -l tests/editor/lsp-actions.lua
nvim --headless -u NONE -i NONE -l tests/plugins/manifests.lua
nvim --headless -u NONE -i NONE -l tests/features/notebook-preview.lua
```

The LSP tests use mock clients with real buffers, windows, commands, and events. They cover capability unions, dynamic registration/removal, rapid reattachment, user mapping preservation, UTF-16 rename positions, stale responses, and signature triggers. Notebook regression checks simulate kernels; they do not launch Jupyter.

The session tests save and restore in fresh Neovim processes. They cover tabs, splits, hidden/shared buffers, root overrides, dirty-buffer protection, simultaneous writers, failed publication, staging cleanup, and legacy sidecar restoration. Python/project checks run real local shell jobs in temporary environments and verify environment isolation, literal quoting, history/repeat, source-aware saving, and Quarto/Jupytext adapters.

File-operation checks use real Oil/Snacks hooks with mock LSP clients and native workspace edits. Tool installation checks mock Mason and never download tools. Buffer-policy checks cover content limits, option restoration across buffer switches/splits, hidden-buffer recovery, converted notebooks, and LSP recovery. Folding checks exercise the Tree-sitter threshold and LSP fallback; health checks run the native command and verify project-local/Mason availability against the tool inventory.

The dashboard and tab-picker checks require Snacks; formatting checks require Conform; statusline/tabline checks require Lualine. The completion contract check requires Blink and blink.lib. None of the regression checks install plugins or parsers, launch language servers, or contact a Git remote. Oil checks create only temporary local repositories.

`tests/run --startup` needs the complete locked plugin graph. It checks first-file startup, FilePost, repeated reload, preserved state, commands, snippet setup, and completion through both InsertEnter and CmdlineEnter. The harness disables parser/tool provisioning and language-server processes, captures startup errors, and returns a failing exit status when assertions fail.

CI provisions the full graph using `tests/integration/install-plugins.lua` with an isolated `XDG_DATA_HOME`. The installer refuses to modify existing plugins at other revisions. CI then runs regressions, startup checks, and the real Molten smoke test on pushes and pull requests.

The Molten smoke test requires a Python host with Molten dependencies and a registered Jupyter kernel. It uses an isolated remote-plugin manifest and verifies kernel startup, execution, cached labels, restart, and deinitialization. Defaults are `python3` on PATH and the `python3` kernel. CI uses Python 3.12 and hash-verified dependencies from `integration/requirements.txt`.

Refresh that Python lockfile with:

```sh
uv pip compile --python-version 3.12 --generate-hashes tests/integration/requirements.in -o tests/integration/requirements.txt
```

Check real Harpoon persistence/navigation with installed Harpoon and Plenary:

```sh
nvim --headless -u NONE -i NONE -l tests/integration/harpoon-root.lua
```

StyLua uses the shared LuaJIT configuration. If installing it through Cargo, use `cargo install stylua --locked --version 2.3.1 --features luajit`.
