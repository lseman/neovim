# Neovim configuration

Personal Neovim setup for code, Markdown, and Quarto/Jupyter notebooks. Space is the leader; comma is the local leader. The default colorscheme is `ayu-mirage`.

## Requirements

- Neovim 0.12+ (the completion setup uses native LSP inline completion).
- Git for plugin installation; a Nerd Font for icons.
- Language servers and formatters for the languages you use. See `lua/plugins/lsp/lspconfig.lua`, `after/lsp/`, and `conform.lua` for the configured tools.
- Notebook workflows additionally need Python with `pynvim`, Jupyter kernels, and Jupytext; rendering Quarto documents needs the Quarto CLI.

Start `nvim` to bootstrap lazy.nvim and install missing plugins. The committed `lazy-lock.json` records plugin revisions. Use `:Lazy` to inspect plugins and `:checkhealth` to diagnose missing dependencies.

## Where things belong

```text
init.lua                       Startup order and leaders
lua/config/
  bootstrap.lua                Find/install lazy.nvim and add it to runtimepath
  providers.lua                Select the Python host for remote plugins
  lazy.lua                     Plugin manager options and category imports
  options.lua                  Editor options
  autocmds.lua                  Editor lifecycle and buffer behavior
  keymaps.lua                  Mapping owner and explicit group dispatcher
  keymaps/                     Core, navigation, and workspace bindings
  diagnostics.lua              Diagnostic presentation
  ui.lua                       Shared borders, spacing, icons, and semantic theme colors
  highlight.lua                Shared highlight customizations
  dashboard.lua                Snacks dashboard layout and actions
  commands.lua                 Reload, health, and keymap-export commands
  workflows.lua                Python workflow setup and bindings
  cmp.lua, luasnip.lua          Completion options and snippets
  env.lua, environment.lua     Compatibility imports for status/environment discovery
  buffer.lua                   Compatibility import for editor.buffer
  health.lua                   Native :checkhealth config checks
  runtime.lua, reload.lua      Shared startup/reload order; preserve live state
  runner.lua, molten_kernel.lua Compatibility imports for existing local configs
lua/editor/
  buffer.lua                   Shared size limits and modified-buffer inspection
  terminal.lua                 Shell/window lifecycle shared by Python actions
  tab_buffers.lua              Tab membership, navigation, safe closing, and picker scope
  tabline.lua                  Lualine buffer list using the same tab membership
  root.lua                     Shared root selection, overrides, and RootInfo
  format.lua                   Save/manual/range formatting policy and FormatInfo
  editing.lua                  Directory creation and utility-window behavior
  completion.lua               LSP capabilities without initializing completion
  statusline.lua               Event-driven environment and kernel display cache
  folding.lua                  Per-window LSP / Tree-sitter folding policy
  lsp/init.lua                 Capability-aware LSP mappings and lifecycle
  lsp/rename.lua, signature.lua Rename prompt and signature triggers
  actions.lua                  Editor actions used by global mappings
  sessions.lua                 Native workspace sessions with tab metadata
  mappings.lua                 Reload ownership for editor/workflow mappings
  keymap_export.lua            Export live mappings to Markdown
lua/features/
  cheatsheet.lua               Interactive shortcut reference
  python/environment.lua       Pure project environment discovery
  python/init.lua              Python execution, history, commands, and local maps
  python/context.lua           Resolve project root, interpreter, and job environment
  notebooks/cells.lua          Shared executable-cell parser, navigation, picker
  notebooks/kernel.lua         Kernel readiness, restart, source context
  notebooks/kernel_picker.lua  Kernel selection UI and open-picker state
  notebooks/state.lua          Molten save/load commands and legacy paths
  notebooks/quarto.lua         Project-aware rendering and execution commands
  notebooks/execution.lua      Notebook execution actions
  notebooks/progress.lua       Molten progress tracking and timer cleanup
  notebooks/jupytext.lua       Project-aware conversion adapter for the pinned plugin
  notebooks/preview.lua        Project-aware Quarto preview process
  oil/git.lua                  Git-status fetching, caching, and signs
lua/plugins/
  ui.lua, editor.lua, ...      Explicit category manifests
  ui/, editor/, ...            Individual plugin specifications
  lsp/completion.lua           Blink, LuaSnip, and autopairs specifications
  ui/themes.lua                Local theme plugin and Ayu dependency
after/lsp/                     Native per-server LSP overrides
local/theme-picker/
  lua/theme_picker/            Saved-theme state, on-demand picker, and background palette cache
  colors/github-dark.lua       Local colorscheme exposed through :colorscheme
tests/                        Headless regression checks
```

Startup selects providers and bootstraps Lazy before loading editor options and plugins. Modules that register editor commands, mappings, or autocommands expose an explicit `setup()` entry point called by startup and reload; requiring those configuration modules alone does not install callbacks. Live runtime state stays in the feature/editor modules. `config/runtime.lua` owns editor setup ordering; reload refreshes configuration and mappings while keeping those stateful module instances. Plugin-specific initialization stays with its specification. LSP attachment uses one `LspAttach` handler.

The local `theme-picker` plugin restores the saved theme before other UI plugins load; its picker UI loads only when opened. Both `<leader>T` and `<leader>uC` open the same picker, with preview, cancellation, and persistent selection. Cold openings display immediately with provisional swatches; a background Neovim samples the real palettes without changing the live editor. Swatches are saved under `stdpath("cache")/theme-picker/` for later sessions. Theme script timestamps, plugin locks, UI/highlight/sampler source, Neovim version, and background preference invalidate cached data. Run `:ThemePaletteRefresh` after changing theme setup options or dependent theme modules that are not tracked by those inputs. Existing saved selections are retained. Snacks loads at startup so its dashboard and big-file hooks can observe the first buffer.

Neovim 0.12 provides native LSP on-type formatting (`vim.lsp.on_type_formatting.enable()`), which is opt-in and requires server support. Conform remains responsible for format-on-save, external formatter selection, and multi-step formatting such as Ruff fixes followed by Ruff formatting. Native `vim.pack` is available, but this configuration uses Lazy for dependency ordering, loading triggers, build hooks, and its management UI.

To add a plugin, put its spec in the appropriate category directory and add an import to that category's manifest. `config/lazy.lua` loads those manifests explicitly: files are not automatically enabled just because they sit in a category directory. Keep preferences and startup wiring under `config/`, shared editor behavior under `editor/`, and domain workflows under `features/`. Old `config.cheatsheet`, `config.environment`, and LSP helper imports remain compatibility aliases; new callers use their canonical paths.

Keep plugin-specific bindings with their plugin spec and global editor bindings in `config/keymaps/` through its dispatcher. Which-key declares groups and discovers descriptions from the real mappings; it does not redefine actions. `<leader>qq` quits globally and closes the preview only in Quarto buffers. HTTP shortcuts belong to Kulala. Consult [KEYMAPS.md](KEYMAPS.md) and the dashboard's shortcut cheatsheet for mappings; the Lua definitions are authoritative. Regenerate the reference with `:KeymapsExport KEYMAPS.md` from a running editor; it includes global and current-buffer mappings.

Shared visual preferences live in `lua/config/ui.lua`: `border`, `spacing`, and `icons`. Semantic colors resolve from the active theme, with separate light/dark fallbacks; Molten highlights, Oil Git signs, and statusline accents follow colorscheme changes. Use `:reload` to refresh editor defaults, diagnostic icons, and semantic highlights. Restart Neovim for border or spacing changes captured by already-loaded plugin options.

Blink and LuaSnip remain unloaded until `InsertEnter` or `CmdlineEnter`; `editor/completion.lua` advertises the completion capabilities before servers initialize. A regression check compares that contract with the pinned Blink implementation when dependencies change.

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
