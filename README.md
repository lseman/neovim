# Neovim configuration

Personal Neovim setup for code, Markdown, and Quarto/Jupyter notebooks. Space is the leader; comma is the local leader. The default colorscheme is `ayu-mirage`.

## Requirements

- Neovim 0.12+ (the completion setup uses native LSP inline completion).
- Git for plugin installation; a Nerd Font for icons.
- Language servers and formatters for the languages you use. See `lua/config/tools.lua`, `after/lsp/`, and `lua/plugins/lsp/conform.lua` for the configured tools.
- Notebook workflows additionally need Python with `pynvim`, Jupyter kernels, and Jupytext; rendering Quarto documents needs the Quarto CLI.

Start `nvim` to bootstrap lazy.nvim and install missing plugins. The committed `lazy-lock.json` records plugin revisions. Use `:Lazy` to inspect plugins and `:checkhealth` to diagnose missing dependencies.

## Where things belong

```text
init.lua                       Version gate, leaders, providers, and bootstrap
lua/config/                    Preferences and startup/reload wiring
  runtime.lua, reload.lua      Explicit setup order; preserve live state
  options.lua, ui.lua          Editor preferences and shared visual settings
  tools.lua                   Language-server/formatter executable and Mason catalog
  autocmds.lua                 General editor events
  commands.lua                 Reload, health, and keymap-export commands
  keymaps/init.lua             One owner for global mapping groups
  keymaps/                     Core, navigation, and workspace bindings
  python.lua                   Python workflow preferences and bindings
  completion.lua               Blink completion preferences
  diagnostics.lua, highlight.lua Diagnostic and highlight presentation
  bootstrap.lua, lazy.lua      Plugin manager and explicit category imports
  providers.lua, health.lua    Python host selection and health reporting
lua/editor/                    Shared editor behavior and policy
  buffer.lua                   Size limits and modified-buffer inspection
  root.lua, format.lua         Shared project-root and formatting policy
  terminal.lua                 Reusable shell/window lifecycle
  tab_buffers.lua, tabline.lua Tab membership, safe closing, and Lualine adapter
  statusline.lua               Cached environment/kernel labels
  folding.lua, editing.lua     Folding policy and editor conveniences
  actions.lua, mappings.lua    Editor actions and mapping ownership
  keymap_export.lua            Export live mappings
  lsp/init.lua                 Capability-aware mappings and client lifecycle
  lsp/capabilities.lua          Completion contract without loading Blink
  lsp/rename.lua, signature.lua Rename prompt and signature triggers
  sessions/init.lua            Session lifecycle, commands, and autosave
  sessions/store.lua           Atomic storage, schema, and native session commands
lua/features/                  Domain workflows and custom interfaces
  dashboard.lua, cheatsheet.lua Dashboard layout and live shortcut reference
  snippets.lua                 Explicit snippet loaders and cleanup
  python/                     Execution, history, project context, and environment
  notebooks/                  Cells, kernels, picker, execution, persistence,
                              progress, Jupytext, and Quarto render/preview
  oil/git.lua                  Git status, caching, and signs
lua/plugins/                   Plugin declarations, options, and integration hooks
  ui.lua, editor.lua, ...      Explicit, sorted category manifests
  editor/completion.lua        Blink specification
  editor/snippets.lua          LuaSnip specification
  editor/autopairs.lua         Bracket-pairing specification
  editor/markdown.lua, minimap.lua, comments.lua
                              Descriptive names for editing plugins
  ui/icons.lua                 File icons; other UI specs stay plugin-specific
  lsp/, notebooks/, ...       Remaining plugin specifications
  lsp/interactive-rename.lua, signature.lua
                              Legacy helper imports; excluded from manifests
after/lsp/                     Native per-server overrides
local/theme-picker/            Local plugin: saved theme, picker, palette cache
tests/
  editor/                     Editor policies, mappings, sessions, and lifecycle
  features/                   Python, notebooks, snippets, dashboard, and Oil
  plugins/                    Complete manifests and pinned completion contract
  theme-picker/               Picker and palette-cache regression checks
  integration/                Startup/reload, completion, Harpoon, and Molten smoke tests
```

Startup selects providers and bootstraps Lazy before loading editor options and plugins. Modules that register editor commands, mappings, or autocommands expose an explicit `setup()` entry point called by startup and reload; requiring those configuration modules alone does not install callbacks. Live runtime state stays in the feature/editor modules. `config/runtime.lua` owns editor setup ordering; reload refreshes configuration and mappings while keeping those stateful module instances. Plugin-specific initialization stays with its specification. LSP attachment uses one `LspAttach` handler.

The local `theme-picker` plugin restores the saved theme before other UI plugins load; its picker UI loads only when opened. Both `<leader>T` and `<leader>uC` open the same picker, with preview, cancellation, and persistent selection. Cold openings display immediately with provisional swatches; a background Neovim samples the real palettes without changing the live editor. Swatches are saved under `stdpath("cache")/theme-picker/` for later sessions. Theme script timestamps, plugin locks, UI/highlight/sampler source, Neovim version, and background preference invalidate cached data. Run `:ThemePaletteRefresh` after changing theme setup options or dependent theme modules that are not tracked by those inputs. Existing saved selections are retained. Snacks loads at startup so its dashboard and big-file hooks can observe the first buffer.

Neovim 0.12 provides native LSP on-type formatting (`vim.lsp.on_type_formatting.enable()`), which is opt-in and requires server support. Conform remains responsible for format-on-save, external formatter selection, and multi-step formatting such as Ruff fixes followed by Ruff formatting. Native `vim.pack` is available, but this configuration uses Lazy for dependency ordering, loading triggers, build hooks, and its management UI.

To add a plugin, put its spec in the appropriate category directory and add an import to that category's manifest. `config/lazy.lua` loads those manifests explicitly: files are not automatically enabled just because they sit in a category directory. Keep preferences and startup wiring under `config/`, shared editor behavior under `editor/`, and domain workflows under `features/`. Legacy imports remain available for local configuration. Use the canonical paths shown above for new code; aliases for `config.cmp`, `config.dashboard`, `config.workflows`, `config.luasnip`, `editor.completion`, and the earlier helper paths preserve existing entry points.

Keep plugin-specific bindings with their plugin spec and global editor bindings in `config/keymaps/` through `config/keymaps/init.lua`. Which-key declares groups and discovers descriptions from the real mappings; it does not redefine actions. `<leader>qq` quits globally and closes the preview only in Quarto buffers. HTTP shortcuts belong to Kulala. Consult [KEYMAPS.md](KEYMAPS.md) and the dashboard's shortcut cheatsheet for mappings; the Lua definitions are authoritative. Regenerate the reference with `:KeymapsExport KEYMAPS.md` from a running editor; it includes global and current-buffer mappings.

Shared visual preferences live in `lua/config/ui.lua`: `border`, `spacing`, and `icons`. Semantic colors resolve from the active theme, with separate light/dark fallbacks; Molten highlights, Oil Git signs, and statusline accents follow colorscheme changes. Use `:reload` to refresh editor defaults, diagnostic icons, and semantic highlights. Restart Neovim for border or spacing changes captured by already-loaded plugin options.

Blink and LuaSnip remain unloaded until `InsertEnter` or `CmdlineEnter`; `editor/lsp/capabilities.lua` advertises the completion capabilities before servers initialize. A regression check compares that contract with the pinned Blink implementation when dependencies change.

Statusline environment and kernel labels are cached per buffer. Buffer/project changes, focus changes, terminal exits, and Molten lifecycle events schedule updates; redraws only read strings. The Python host is queried after Molten initialization, never to populate an idle statusline. Lualine keeps its normal event refreshes, with a one-second idle refresh.

## Configured stack

| Area | Components |
| --- | --- |
| UI and search | Snacks dashboard, pickers, explorer and terminal; Which-key; Lualine; Ayu |
| Navigation | Oil, Harpoon, Flash |
| Editing | Treesitter, mini.map, Grug Far, TODO comments, render-markdown, Nabla, Kulala |
| Completion | blink.cmp, LuaSnip, nvim-autopairs |
| Language tooling | nvim-lspconfig, Mason, lazydev, Conform; local rename/signature helpers |
| AI | Copilot through native LSP inline completion |
| Git | Gitsigns and Snacks Git/Lazygit integrations |
| Notebooks | Molten, Jupytext, Quarto, Otter |

The Python provider tries the dedicated `stdpath("data")/python-host/bin/python` first, then available system Python candidates, selecting the first that imports `pynvim`. This keeps remote plugins independent of project virtual environments.

## Maintenance and runtime behavior

- `:RootInfo` explains the selected project root and candidates. `:ProjectRoot /path/to/project` sets a tab override; `:ProjectRoot!` clears it. A `vim.b.project_root` override takes priority. Otherwise the most specific enclosing LSP workspace, project marker, or Python environment wins; Copilot is ignored. Symlinks are resolved, new files work, and no command changes cwd. Customize `vim.g.project_root_markers` and `vim.g.project_root_lsp_ignore` if needed.
- File search, project grep, Harpoon lists, Python execution, and project terminals share that root. `<leader>ff` / `<leader>fF` search project/cwd; `<leader>sg` / `<leader>sG` grep project/cwd; `<leader>ft` / `<leader>fT` open project/cwd terminals. Harpoon stores absolute paths, and existing relative entries in the project's list are migrated when the list is used.
- `:ToolsInfo` lists configured language servers and formatters, executable paths, project environment providers, and missing tools. `:ToolsInstall` installs missing selected tools through Mason. LSP launches, formatters, and tool reporting share executable resolution: project Python environments and `node_modules/.bin` take priority. An available formatter fallback satisfies its chain; Biome is selected for formatting only when project configuration exists. `:ConfigHealth` uses the same inventory and source project context, distinguishing missing selected tools, optional fallbacks, and system toolchains. `gofmt` comes from the Go toolchain and must be installed separately. Installation is explicit; these commands do not start language servers.
- Oil and Snacks file renames advertise LSP file-operation support, allowing capable servers to update imports before the rename and receive a notification afterward. Oil keeps resulting edits unsaved for review. Support depends on the server.
- `:BufferInfo` explains shared content limits: 1 MiB, more than 20,000 lines, or average line length above 1,000 bytes restrict LSP attachment, completion, formatting, folding, and persistent undo. Tree-sitter highlighting and folding share a lower 200 KiB threshold; LSP folding remains available below the general resource limits. The policy measures displayed content, including converted notebooks, without replacing filetypes. Guards recover when content shrinks, including hidden buffers; enabled language servers reattach or restart. Window folding is restored when switching buffers, with independent state for splits. Content changes are coalesced over 200 ms.
- `:FormatInfo` reports the root, selected formatter executable, availability, and skip reasons. Save, manual (`:Format` / `<leader>fm`), and range (`:FormatRange`) share resource guards and formatter fallback policy. Autoformat toggles and SQL/Terraform exclusions apply only to saving. Bang on manual/range commands bypasses size/vendor guards, while utility and unmodifiable buffers stay protected. Python uses Ruff with no LSP formatting fallback in every mode.
- Saving a normal file creates missing parent directories. Help, man, quickfix, health, and similar utility windows are unlisted and close with `q`. Uncounted `j`/`k` follow wrapped display lines; counted motions retain physical-line behavior. `]e` / `[e` navigate errors only and accept counts.

- Buffers belong to tabs where they have been opened or visited, in visit order. New tabs start with their visible buffers; `:tab split` shares its source buffer. Tab/Shift-Tab, Ctrl-]/Alt-[, Ctrl-1–9, the Lualine buffer list, `,`, and `<leader>fb` follow that tab's membership. Utility buffers are excluded from navigation. `<leader>fB` opens the global **All Buffers** picker to bring a buffer into the current tab.
- `<leader>bd`, `<leader>bD`, and deletion inside the tab's buffer picker preserve buffers owned by another tab. Closing a tab-private modified buffer is refused until it is saved; closing other buffers never forces away changes. Direct `:bdelete` / `:bwipeout` and deletion from **All Buffers** retain Neovim's global behavior. Membership survives `:reload`; closing a tab leaves its hidden buffers available through **All Buffers**.

- `:ConfigHealth` (or `:checkhealth config`) checks configuration dependencies without loading optional plugins. `:HealthCheck` remains an alias.
- Type `:reload` (expands to `:Reload`) to reload shared UI preferences, editor options, mappings, autocommands, diagnostics, highlights, and workflow commands. `:Rconf` remains an alias; scripts can call `vim.cmd.Reload()`. It preserves terminals and Python history, removes obsolete owned mappings, and leaves mappings replaced by other owners alone. Restart Neovim after changing plugin specs, providers, or helper implementations.
- Python runs, Ruff formatters, Jupytext conversion, Quarto render/preview, and Basedpyright interpreter selection resolve their project environment explicitly. Buffer switches do not change Neovim's `PATH` or `VIRTUAL_ENV`; the inherited environment remains the fallback. Python terminals are reused per project/environment, and history/repeat retain the original execution context. Restart an existing LSP client after changing its project environment; the remote Python plugin host stays separate.
- Large-buffer guards use displayed content instead of notebook file size. Shared limits are 1 MiB for editor/LSP/formatting guards and 200 KiB for Tree-sitter work. Snacks uses the same 1 MiB threshold and also detects minified files.
- Mason installs the configured tool list; `vim.lsp.enable` owns server activation. Folding switches between LSP and Tree-sitter as clients attach and detach, including multiple windows.
- `:FormatDisable` / `:FormatEnable` control global format-on-save. Their bang forms change only the current buffer; formatting runs only when both scopes permit it.
- Notebook navigation and the cell picker share the same executable-fence parser, excluding illustrative fences and nested examples. Kernel startup and restart retain the source buffer/cursor, match exact kernel IDs, and cancel stale work after edits or buffer deletion.
- `:PyRunSelection` accepts explicit line ranges; visual selections use Neovim's region extraction. Python code and paths are escaped before reaching the shell. `:PyRunArgs` accepts shell argument syntax.

## Validation

Run `stylua --check .` (StyLua 2.3.1 with LuaJIT syntax) and `tests/run`. CI uses the existing shared `stylua.toml`; the repository has been formatted to establish the baseline. See [tests/README.md](tests/README.md) for the headless checks. They exercise configuration behavior without installing plugins or starting real language servers; dashboard and plugin-spec checks require the corresponding plugins to be installed already.

Molten state is saved separately for each notebook path. To recover a save from the older filename-based layout, open the original notebook and run `:MoltenStateLoad!`, then run `:MoltenStateSave` to save it under the new name.

Workspace sessions save automatically on normal editor exit, keyed by project root and Git branch. Restore explicitly with `:SessionLoad` / `<leader>ss`, choose with `:SessionSelect` / `<leader>sS`, or restore the latest with `:SessionLast` / `<leader>sL`. The dashboard also offers restore. `:SessionSave` saves immediately; `:SessionStop` / `<leader>sX` disables autosave until an explicit save or restore. Headless runs skip autosave unless `vim.g.workspace_session_autosave = true`; set it to `false` to disable automatic saving globally.

Sessions atomically bundle native session commands with tab metadata, preserving tabs, splits, folds, named buffers (including hidden tab membership), and project-root overrides under `stdpath("state")/workspace-sessions/`. They do not save unsaved text, terminal processes, or notebook kernels. Restoration refuses while normal buffers contain unsaved changes. The workspace anchors to the first opened project; `:ProjectRoot` updates that anchor.

LSP action shortcuts are buffer-local and appear only when an attached server supports the action. Capabilities combine across servers and refresh on attach, detach, and dynamic registration. User buffer-local replacements survive refreshes. Diagnostic navigation (`[d`, `]d`) and `<leader>dl` remain available without an LSP client.

Syntax selection uses Neovim 0.12 defaults: `van` selects a node, Visual `an` expands, and `in` shrinks. `]n` / `[n` move between nodes; `]N` / `[N` extend to siblings. Visual `<C-Space>` expands to a parent node. Function/class text objects (`af`, `if`, `ac`, `ic`) remain available. `<leader>tn` creates a new tab.

Quickfix (`[q` / `]q`) and location-list (`[l` / `]l`) navigation honor counts. Ctrl-Q checks all normal buffers for unsaved changes before confirming a full exit. Python terminal actions preserve the source window when `focus_terminal = false` and leave terminal windows that were repurposed for editing alone.

The test runner isolates state and caches in temporary directories while using the installed plugins. Keep local backup copies under the ignored `backups/` directory; Git history retains older configuration versions.

Simultaneous session saves use independent staging files and publish one complete snapshot; the last successful writer wins. A failed save retains the previous snapshot. Older native `.vim` sessions with JSON sidecars remain readable.

CI installs the complete plugin graph at locked revisions and runs `tests/run --startup` to check real startup, repeated reload, and both completion triggers. This smoke test skips parser/tool provisioning and language-server processes; regression tests and the real Molten smoke test cover their separate workflows.

Completion, snippets, and autopairs each have a single plugin specification. Importing `features.snippets` does not configure LuaSnip; its explicit `setup()` installs loaders and cleanup when LuaSnip loads. `config.luasnip` retains the former require-for-setup behavior for compatibility. Session lifecycle state stays in `editor.sessions`; its private store handles atomic bundles and legacy files without exposing filesystem details to callers.
