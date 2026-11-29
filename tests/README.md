Run the LSP module regression checks without installing plugins or starting language servers:

```sh
nvim --headless -u NONE -i NONE -l tests/lsp-modules.lua
```

The checks use Neovim buffers and floating windows with mock LSP clients. They cover the lazy LSP configuration callback, rename submission/cancellation, UTF-16 positions, stale prepare responses, and signature triggers across multiple clients.

`lua/editor/lsp/init.lua` uses the helpers under `lua/editor/lsp/`. They are not lazy.nvim plugin specifications:

- `rename.lua`: `<leader>rn` opens a rename prompt. Enter confirms; Escape cancels. The selected server's prepare-rename capability and position encoding are respected.
- `signature.lua`: installs automatic signature help on LSP attachment, using each attached server's trigger and retrigger characters. `<leader>sh` remains the manual signature-help shortcut.

Check the complete plugin spec tree using the installed Lazy parser:

```sh
nvim --headless -u NONE -i NONE -l tests/lazy-specs.lua
```

This does not install or initialize plugins. Every category import in `config/lazy.lua` uses a named function to load its explicit manifest. This prevents directory scanning from treating helper modules as plugin specifications. The parser check also verifies representative plugins from all six categories, including Flash, which must be listed explicitly.

Run all checks from the configuration root:

```sh
tests/run
```

The dashboard check requires an installed `snacks.nvim`. The editor regression check requires an installed `conform.nvim`; it covers Markdown/Quarto hard breaks, formatter project discovery and fallback selection, parser installation, and reparse timer cleanup, cancellation, and size limits without running external formatters or installing parsers. The other checks cover the shortcut cheatsheet and theme picker using real Neovim buffers and windows.

`runner-workflows.lua` and `project-context.lua` require Python 3 and `/bin/sh`. It checks literal snippet/file quoting, multiline selections, terminal reuse and restart, switching between existing project buffers, and large-file formatting guards using temporary files and local shell jobs.

`modernization.lua` covers project context isolation and terminal state across reloads, idempotent autocommands, independent global/buffer format toggles, one-shot FilePost, per-window folding on attachment/detachment, and notebook-aware buffer-size guards.

`project-context.lua` launches real Python jobs in two project environments, checks independent terminal sessions, history/repeat context, Jupytext argument quoting, Quarto preview environment/cleanup, and native LSP override discovery.

`reload-mappings.lua` checks stale mapping removal, preservation of user replacements, deleted buffers, live Markdown export, `:Reload` / typed `:reload` / legacy `:Rconf`, and shared UI preference refresh.

`keymap-ownership.lua` verifies Which-key contains only groups, HTTP actions have one owner, and Quarto's close-preview key is scoped to its buffers.

`notebook-features.lua` exercises executable fences, navigation/picker consistency, real Neovim commands and events with simulated kernels, source/cursor preservation, queued requests, restarts, stale edits, and progress cleanup. It does not launch Jupyter.

`oil-git.lua` requires Git and creates a temporary repository to check literal filenames, renames, and directory signs. It also checks late responses and deleted buffers using controlled subprocess callbacks. No remote is used.

Run the real Molten smoke test with:

```sh
MOLTEN_PYTHON=/path/to/python MOLTEN_KERNEL=python3 tests/run --molten
```

The smoke test needs Molten in Lazy's data directory, a Python host with Molten's dependencies, and a registered Python Jupyter kernel. The defaults are `python3` on PATH and the `python3` kernel. The test uses a temporary remote plugin manifest and verifies cell execution before and after a kernel restart. Set `NVIM` to use a different Neovim binary.

GitHub Actions runs both commands on pushes and pull requests with the plugin revisions in `lazy-lock.json`.

With the full plugin set installed, check actual first-file startup and FilePost loading:

```sh
nvim --headless -u ./init.lua lua/features/python/environment.lua '+luafile tests/integration/startup.lua' +qa
```

Formatting is checked with StyLua 2.3.1 and the shared LuaJIT configuration:

```sh
stylua --check .
```

When installing StyLua through Cargo, enable LuaJIT parsing with `cargo install stylua --locked --version 2.3.1 --features luajit`.

CI fixes Python at 3.12 and installs the complete smoke-test dependency set from `tests/integration/requirements.txt` with hash verification. To refresh that lockfile:

```sh
uv pip compile --python-version 3.12 --generate-hashes tests/integration/requirements.in -o tests/integration/requirements.txt
```

`ui.lua` checks semantic highlights across theme changes, shared popup and completion borders, and diagnostic icons. `theme-palettes.lua` exercises real background sampling and cache reuse in a fresh Neovim process, source/lock/style/background invalidation, corrupt-cache recovery, superseded workers, picker close races, and sampler launch failure. Its temporary cache is isolated from the user's palette cache.

`tab-buffers.lua` checks independent tab membership, navigation, new/cloned tabs, shared and modified buffers, split preservation, safe close-others, utility buffers, reloads, and picker actions. `tab-picker.lua` uses the installed Snacks picker to verify per-tab filtering and the All Buffers shortcut. `tabline.lua` uses the installed `lualine.nvim` to check rendering and positional jumps against the same membership list. CI installs the locked Lualine revision alongside the other test plugins.

`completion.lua` requires the locked `blink.cmp` and `blink.lib` plugins and checks the independent LSP capability contract against Blink's implementation. `statusline.lua` counts discovery, environment copies, and mocked Python RPC calls to verify redraws use cached values; it checks inactive windows, refresh coalescing, environment changes, Molten lifecycle changes, and real Lualine callbacks. The real Molten smoke test also checks cached kernel labels on startup and deinitialization.

With the full plugin set installed, exercise both first-use completion triggers:

```sh
nvim --headless -u ./init.lua lua/features/python/environment.lua '+luafile tests/integration/completion.lua' +qa
COMPLETION_EVENT=CmdlineEnter nvim --headless -u ./init.lua lua/features/python/environment.lua '+luafile tests/integration/completion.lua' +qa
```

`project-root.lua` covers nested packages and workspaces, sibling-prefix rejection, Copilot exclusion, buffer/tab overrides, spaces, symlinks and new files, root/cwd search and terminal shortcuts, Harpoon options, and Python root agreement. `format-policy.lua` exercises shared skip rules, explicit overrides, and actual Conform execution with an isolated test formatter. `editing.lua` verifies saving into new directories, safe utility closing, counted wrapped motions, and error-only diagnostic navigation.

With Harpoon and Plenary installed, check actual mark persistence/navigation without touching user data:

```sh
nvim --headless -u NONE -i NONE -l tests/integration/harpoon-root.lua
```

`sessions.lua` saves and restores native sessions in separate Neovim processes with isolated state. It checks split/tab layouts, hidden and shared buffers, root overrides, dirty-buffer protection, malformed metadata, and autosave controls. `lsp-capabilities.lua` checks capability unions, native hover adoption, dynamic registration/removal, detach cleanup, user mapping preservation, and idempotent handler wrapping.

`tests/run` creates disposable state and cache directories for every run. `editing.lua` checks real counted quickfix/location-list commands and confirmation for hidden modified buffers. `lsp-capabilities.lua` includes rapid detach/reattach races. `terminal-lifecycle.lua` checks background execution focus and safe reuse of terminal windows for regular editing with a real shell.

`session-concurrency.lua` stages two native sessions simultaneously in separate Neovim instances, checks that layout and metadata belong to the same writer, injects a publication failure, and verifies legacy sidecar restoration.

Run `tests/run --startup` with all locked plugins installed. It checks real first-file startup, repeated reload, preserved state, commands, and both completion-loading paths. The harness disables parser/tool installation and language-server processes, records startup error notifications, and returns a nonzero exit status on failed assertions. CI provisions the full graph with `tests/integration/install-plugins.lua` in an isolated `XDG_DATA_HOME`; the installer refuses to modify existing plugins at other revisions.

`source-state.lua` checks explicit, relative, hidden, and unloaded Python file targets, including blocked execution after a failed target save. `modernization.lua` checks reload with LSP folding in existing split windows. `preview-lifecycle.lua` checks aborted quits, multiple source windows, explicit preview closure, and callback cleanup.
