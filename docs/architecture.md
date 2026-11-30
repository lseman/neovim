# Architecture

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
  bootstrap.lua, lazy.lua      Plugin manager and category imports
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
  startup.lua                  Start classification and automatic session restore
  explorer/                    Sidebar lifecycle, its session state, drag and drop
lua/plugins/                   Plugin declarations, options, and integration hooks
  ui/, editor/, navigation/,  Every module here is a plugin spec, imported by
  lsp/, git/, notebooks/      config/lazy.lua; helper modules belong elsewhere
  ui/snacks/                  Snacks spec (init.lua), shortcuts, and picker options
after/lsp/                     Native per-server overrides
local/theme-picker/            Local plugin: saved theme, picker, palette cache
tests/
  editor/                     Editor policies, mappings, sessions, and lifecycle
  features/                   Python, notebooks, snippets, dashboard, and Oil
  plugins/                    Plugin imports and pinned completion contract
  theme-picker/               Picker and palette-cache regression checks
  integration/                Startup/reload, completion, Harpoon, and Molten smoke tests
```

## Conventions

To add a plugin, put its spec in the appropriate category directory under `lua/plugins/`; `config/lazy.lua` imports every module there, including directories that have an `init.lua`. A new category also needs an entry in that file. Keep preferences and startup wiring under `config/`, shared editor behavior under `editor/`, and domain workflows under `features/`.

Keep plugin-specific bindings with their plugin spec and global editor bindings in `config/keymaps/` through `config/keymaps/init.lua`. Which-key declares groups and discovers descriptions from the real mappings; it does not redefine actions. `<leader>q` is reserved for quitting (`qq` window, `qQ` all). Quarto shortcuts live under `<leader>Q`, where `Qq` closes the preview in Quarto buffers; grep and diagnostics fill the quickfix list from `<leader>xg` and `<leader>xd`. HTTP shortcuts belong to Kulala. Consult [KEYMAPS.md](../KEYMAPS.md) and the dashboard's shortcut cheatsheet for mappings; the Lua definitions are authoritative. Regenerate the reference with `:KeymapsExport KEYMAPS.md` from a running editor; it includes global and current-buffer mappings.

## Startup, reload, and shared state

Startup selects providers and bootstraps Lazy before loading editor options and plugins. Modules that register editor commands, mappings, or autocommands expose an explicit `setup()` entry point called by startup and reload; requiring those configuration modules alone does not install callbacks. Live runtime state stays in the feature/editor modules. `config/runtime.lua` owns editor setup ordering; reload refreshes configuration and mappings while keeping those stateful module instances. Plugin-specific initialization stays with its specification. LSP attachment uses one `LspAttach` handler.

The local `theme-picker` plugin restores the saved theme before other UI plugins load; its picker UI loads only when opened. Both `<leader>T` and `<leader>uC` open the same picker, with preview, cancellation, and persistent selection. Cold openings display immediately with provisional swatches; a background Neovim samples the real palettes without changing the live editor. Swatches are saved under `stdpath("cache")/theme-picker/` for later sessions. Theme script timestamps, plugin locks, UI/highlight/sampler source, Neovim version, and background preference invalidate cached data. Run `:ThemePaletteRefresh` after changing theme setup options or dependent theme modules that are not tracked by those inputs. Existing saved selections are retained. Snacks loads at startup so its dashboard and big-file hooks can observe the first buffer.

Shared visual preferences live in `lua/config/ui.lua`: `border`, `spacing`, and `icons`. Semantic colors resolve from the active theme, with separate light/dark fallbacks; Molten highlights, Oil Git signs, and statusline accents follow colorscheme changes. Use `:reload` to refresh editor defaults, diagnostic icons, and semantic highlights. Restart Neovim for border or spacing changes captured by already-loaded plugin options.

## Plugin notes

Neovim 0.12 provides native LSP on-type formatting (`vim.lsp.on_type_formatting.enable()`), which is opt-in and requires server support. Conform remains responsible for format-on-save, external formatter selection, and multi-step formatting such as Ruff fixes followed by Ruff formatting. Native `vim.pack` is available, but this configuration uses Lazy for dependency ordering, loading triggers, build hooks, and its management UI.

Blink and LuaSnip remain unloaded until `InsertEnter` or `CmdlineEnter`; `editor/lsp/capabilities.lua` advertises the completion capabilities before servers initialize. A regression check compares that contract with the pinned Blink implementation when dependencies change.

Completion, snippets, and autopairs each have a single plugin specification. Importing `features.snippets` does not configure LuaSnip; its explicit `setup()` installs loaders and cleanup when LuaSnip loads. Session lifecycle state stays in `editor.sessions`; its private store handles atomic bundles and legacy files without exposing filesystem details to callers.

Statusline environment and kernel labels are cached per buffer. Buffer/project changes, focus changes, terminal exits, and Molten lifecycle events schedule updates; redraws only read strings. The Python host is queried after Molten initialization, never to populate an idle statusline. Lualine keeps its normal event refreshes, with a one-second idle refresh.

The Python provider tries the dedicated `stdpath("data")/python-host/bin/python` first, then available system Python candidates, selecting the first that imports `pynvim`. This keeps remote plugins independent of project virtual environments. The selected path is cached in `stdpath("state")/python-host.txt`; delete that file after changing or creating a host.
