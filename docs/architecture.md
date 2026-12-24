# Architecture

## Where things belong

```text
init.lua                       Version gate, leaders, and bootstrap
lua/config/                    Preferences and startup/reload wiring
  runtime.lua, reload.lua      Explicit setup order; preserve live state
  options.lua, ui.lua          Editor preferences and shared visual settings
  autocmds.lua                 General editor events
  commands.lua                 Reload, health, and keymap-export commands
  keymaps/init.lua             One owner for global mapping groups
  keymaps/                     Core, navigation, and workspace bindings
  python.lua                   Python workflow preferences and bindings
  completion.lua               Blink completion preferences
  snacks/keys.lua, picker.lua   Snacks shortcuts and picker preferences
  diagnostics.lua, highlight.lua Diagnostic and highlight presentation
  bootstrap.lua, lazy.lua      Plugin manager and category imports
  notebook.lua, health.lua     Jupyter bridge interpreter and health reporting
lua/editor/                    Shared editor behavior and policy
  buffers/init.lua             Size limits and modified-buffer inspection
  buffers/tabs.lua             Tab membership, safe closing, session snapshots
  buffers/picker.lua           Snacks filtering and tab-aware deletion
  buffers/tabline.lua          Lualine adapter
  root.lua, format.lua         Shared project-root and formatting policy
  terminal.lua                 Reusable shell/window lifecycle
  tasks/init.lua               Project commands, cancellation, quickfix
  tasks/discovery.lua          Named command discovery
  tasks/history.lua            Per-project command history and persistence
  tasks/status.lua             Elapsed time and status updates
  tools/init.lua               Executable resolution and Mason installation
  tools/catalog.lua            Language server and formatter definitions
  tools/plan.lua               Tool selection, fallbacks, and availability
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
  dashboard.lua               Dashboard layout
  cheatsheet/                 Shortcut collection and rendering
  notebook/lsp.lua            Notebook language server lifecycle and requests
  notebook/source.lua         Combined Python source and cell diagnostics
  notebook/runtime.lua        Live kernel requests and hover
  notebook/*completion.lua    Blink sources for static and runtime results
  snippets.lua                 Explicit snippet loaders and cleanup
  python/                     Commands, execution, history, context, and environment
  oil/git.lua                  Git status, caching, and signs
  startup.lua                  Start classification and automatic session restore
  explorer/                    Sidebar lifecycle, its session state, drag and drop
lua/plugins/                   Plugin declarations, options, and integration hooks
  ui/, editor/, navigation/,  Flat category folders of plugin specifications,
  lsp/, git/, notebooks/      imported by config/lazy.lua
  ui/snacks.lua               Snacks declaration and lifecycle integration
after/lsp/                     Native per-server overrides
local/theme-picker/            Local plugin: saved theme, picker, palette cache
local/notebook.nvim/           Independent notebook viewer/editor and kernel client
  lua/notebook/               Document, output reducer, renderer, view, kernel transport
  python/bridge.py            Owned Jupyter kernel, JSON-lines commands and events
tests/
  editor/                     Editor policies, mappings, sessions, and lifecycle
  features/                   Python, notebooks, snippets, dashboard, and Oil
  plugins/                    Plugin imports, completion contract, and editor-action checks
  theme-picker/               Picker and palette-cache regression checks
  notebook/                   Notebook JSON, output, rendering, and save checks
  integration/                Startup/reload, completion, Harpoon, and independent kernel smoke tests
```

## Conventions

To add a plugin, put its Lua specification file in the appropriate flat category folder under `lua/plugins/`. A new category also needs an import in `config/lazy.lua`. Keep helper modules out of the plugin tree: preferences and startup wiring belong under `config/`, shared editor behavior under `editor/`, and domain workflows under `features/`. For example, `plugins/ui/snacks.lua` declares Snacks, `config/snacks/` holds its picker preferences and shortcuts, and `features/explorer/` implements the custom explorer behavior.

Use a folder when a module has several cooperating implementation files (such as `editor/sessions/`, `editor/lsp/`, and `features/python/`). Use `init.lua` only when the folder itself exposes an interface through `require("folder.name")`; configuration helper folders such as `config/snacks/` need no empty entry point. Keep `after/lsp/` for native server overrides and `local/theme-picker/` as its own plugin runtime. Tests mirror editor, feature, and plugin responsibilities, with separate integration and theme-picker checks.

`local/notebook.nvim/` is a standalone plugin runtime as well. Its Lua modules do
not require config/editor/features modules. The plugin declaration supplies an
interpreter and optional rendering dependencies; the Python bridge uses
`jupyter-client` directly. `:NotebookOpen` creates a rendered view and source-cell
editors, preserving the original notebook object for explicit saves. This is the
direct reader for `.ipynb` files. No Jupytext, Quarto, Molten, Otter, or Python
remote-plugin host is used. `config/notebook.lua` selects the ordinary bridge
interpreter and checks imports asynchronously. The plugin discovers project kernels independently.
Concurrent requests for the same interpreter and imports share one probe. Successful results
are cached for 30 seconds. Stopping, closing, or reloading the notebook invalidates pending
execution. Commands and the file reader register at startup, while execution, navigation,
and output inspection load on demand.
Cell transactions and bounded undo/redo live in `notebook/cells.lua`.
`notebook/editing.lua` rebinds editors and transient display references by cell
identity after structural changes; `notebook/status.lua` owns clocks and view-only
execution indicators. `notebook/recovery.lua` owns private, atomic per-session
checkpoints and immutable model snapshots; draft and view changes avoid rewriting
unchanged output payloads. Recovery comparisons use isolated read-only buffers.
`notebook/outline.lua` caches headings/previews, evaluates section folds through
constant-time row lookups, and restores window options when leaving a notebook. `notebook/actions.lua` supplies the context-sensitive action
picker. Document dirty checks use a canonical model hash, independent of JSON
object key order. None of these modules need the configuration's helper modules.

Keep plugin-specific bindings with their plugin spec or a focused `config/` helper (such as `config/snacks/keys.lua`), and global editor bindings in `config/keymaps/` through `config/keymaps/init.lua`. Which-key declares groups and discovers descriptions from the real mappings; it does not redefine actions. `<leader>q` is reserved for quitting (`qq` window, `qQ` all). grep and diagnostics fill the quickfix list from `<leader>xg` and `<leader>dq`. HTTP shortcuts belong to Kulala. Consult [KEYMAPS.md](../KEYMAPS.md) and the dashboard's shortcut cheatsheet for mappings; the Lua definitions are authoritative. Regenerate the reference with `:KeymapsExport KEYMAPS.md` from a running editor; it includes global and current-buffer mappings.

## Shortcut organization

Space is the leader. Groups follow the task; lowercase normally selects the
project/current item, while uppercase selects a broader scope or alternate view.
Which-key shows the groups after Space. Open the live cheatsheet with `<leader>?s`
and search mappings with `<leader>?k`.

| Group | Purpose | Everyday shortcuts (after Space) |
| --- | --- | --- |
| `f` | Files | `ff` project, `fF` cwd, `fr` recent, `fc` config, `fp` projects, `fo` Oil at cwd, `fe` reveal, `fR` rename file |
| `b` | Buffers | `bb` current tab, `bB` all, `bn` new, `bh`/`bl` previous/next, `bd` close, `bD` close others, `bS` scratch picker |
| `c` | Code/LSP | `ca` action, `cf` format, `cr` rename symbol, `cd` type definition, `ck` signature, `cs`/`cS` document/workspace symbols, `ct` symbol tree, `cl` LSP list, `co` context, `cx` code lens |
| `d` | Diagnostics | `dl` line, `dd` project picker, `dD` buffer picker, `dt`/`dT` project/buffer Trouble, `dq` send to quickfix |
| `s` | Search/history | `sg`/`sG` project/cwd grep, `sw` word/selection, `sB` open buffers, `sR` resume, `su` undo, `sm` marks, `sj` jumps |
| `r` | Replace | `rr` project replace, `rw` current word, `rR` visual selection, `rs` temporary replace window |
| `g` | Git | `gg` Lazygit, `gs` status, `gd` diff picker, `gb` branches, `gl` log, `gL` line history, `gf` file history, `go` browser |
| `gh` | Git hunks | `ghs` stage, `ghr` reset, `ghp` preview, `ghu` undo stage, `ghb` blame, `ghd` diff; uppercase `S`/`R` act on the buffer |
| `h` | Harpoon | `ha` add, `hm` list, `hd` remove, `hc` clear |
| `t` | Tabs | `tn` new, `tc` close, `to` close others, `th`/`tl` previous/next |
| `j` | Project tasks | `jt` run, `jr` repeat, `jx` cancel, `jq` quickfix output |
| `T` | Terminals | `Tt` project, `TT` cwd; Ctrl-T keeps its existing terminal behavior |
| `S` | Sessions | `Ss` save and enable autosave, `Sl` load project, `Sf` find saved workspace, `SL` load last, `Sx` stop autosave |
| `p` | Python | `pr` run file, `pR` repeat, `pa` arguments, `pi` interactive, `pl` line, `pv` selection, `ph` history, `pt` terminal |
| `m` | Notebook execution | `mr` current cell, `ma` all cells |
| `mk` | Notebook kernel | `mki` start, `mkx` interrupt, `mkr` restart, `mks` stop |
| `mo` | Notebook images | `moi` opens a larger image preview |
| `k` | HTTP | `kr` run, `ka` run all, `kR` scratchpad |
| `l` | LSP progress | `lp` toggle, `lh` history, `lH` clear history, `lc` clear active |
| `n` | Notifications | `nn` picker, `nh` history, `nd` dismiss |
| `x` | Lists | `xq`/`xl` quickfix/location Trouble, `xQ`/`xL` pickers, `xg` grep to quickfix, `xt`/`xT` TODO lists |
| `u` | Display | `uC` colorscheme, `uR` Markdown, `uo` context; other existing display toggles remain here |
| `?` | Help/config | `?s` cheatsheet, `?k` keymaps, `?h` help, `?c` commands, `?p` plugin specs, `?H` config health |
| `w`, `q` | Write/quit | `ww` save, `wW` save all, `qq` quit window, `qQ` quit all |

F1–F12 retain their existing behavior, including unassigned keys. Clipboard,
save/quit, select-all, undo/redo, completion, snippet, terminal, resizing, and
Ctrl-based navigation shortcuts retain their behavior. Tab/Shift-Tab still cycle
buffers. The direct `;`, `.`, `,`, `\`, Space-Space, Space-`.` and Space-`/`
shortcuts also stay available. Native `gd`, `gD`, `gr`, `gI`, and `K` LSP motions
are unchanged. `[c`/`]c` navigate Git hunks; `[C` jumps to Treesitter context.

### Moved shortcuts

These are replacements, without aliases that would delay group prefixes.

| Previous | Current | Action |
| --- | --- | --- |
| `fc`, `fk`, `fh`, `sC`, `sp`, `ch` | `?s`, `?k`, `?h`, `?c`, `?p`, `?H` | Cheatsheet, keymaps, help, commands, plugin specs, health |
| `fC` | `fc` | Config files |
| `fb`, `fB` | `bb`, `bB` | Tab/all buffers |
| `fm`, `rn`, `D`, `sh` | `cf`, `cr`, `cd`, `ck` | Format, rename symbol, type definition, signature |
| `fs`, `fS`, `cs` | `cs`, `cS`, `ct` | Document symbols, workspace symbols, Trouble symbol tree |
| `cR`, `cw` | `fR`, `fo` | Rename file, Oil at cwd |
| `fd`, `sD`, `xx`, `xX`, `xd` | `dd`, `dD`, `dt`, `dT`, `dq` | Diagnostic views/export |
| `sq`, `sl`, `xQ`, `xL` | `xQ`, `xL`, `xq`, `xl` | Quickfix/location pickers and Trouble lists |
| `sr`, `sR` (visual), `rF` | `rr`, `rR`, `rs` | Replace project, selection, temporary window |
| `ft`, `fT`, `T` | `Tt`, `TT`, `uC` | Project/cwd terminals, theme picker |
| `gk`, `gb` | `gb`, `go` | Git branches, browser |
| `Ss` | `Sf` | Select saved workspace; `Ss` now saves explicitly |
| `py`, `pr`, `ps` (visual) | `pr`, `pR`, `pv` | Run Python, repeat, selection |
| `fn` | `nn` | Notification picker |

The earlier organization pass also moved Git hunk actions from `h…` to `gh…`,
Git display toggles from `tb`/`td` to `uB`/`uD`, context actions from `tg`/`tG`
to `uo`/`co`, Markdown rendering from `mp` to `uR`, session actions from
`ss`/`sS`/`sL`/`sX` to `Sl`/`Sf`/`SL`/`Sx`, scratch selection from `S` to
`bS`, notification history/dismiss from `n`/`un` to `nh`/`nd`, file reveal from
`nf` to `fe`, and Lazygit from `lg` to `gg`.

Surround editing uses `mini.surround` with a `gs` prefix so Flash retains `s`/`S`.
Use `gsaiw"` to quote a word, `gsr"'` to replace double quotes with single quotes,
and `gsd'` to remove single quotes. Select text and press `gsa` followed by a
surrounding character to wrap the selection. `gsf`/`gsF` find surroundings and
`gsh` highlights them. Use `)` for tight parentheses or `(` for padded ones.

## Startup, reload, and shared state

After bootstrap, `config/runtime.lua` applies editor preferences before loading Lazy. It then sets up events, editor modules, features, and finally mappings and commands. Each phase reports failures by module. Plugin initialization runs once.

On reload, the dispatcher refreshes configuration modules, keymap groups, and editor actions. The UI module refreshes its contents in place so existing callbacks see the new preferences. Editor and feature modules retain their state, including live jobs, terminals, and session data. Restart after moving files or changing a stateful module. Mapping ownership uses direct lookups where possible and checks the original scope when a local binding hides a global shortcut.

The local `theme-picker` plugin restores the saved theme before other UI plugins load; its picker UI loads only when opened. `<leader>uC` opens the picker, with preview, cancellation, and persistent selection. Cold openings display immediately with provisional swatches; a background Neovim samples the real palettes without changing the live editor. Swatches are saved under `stdpath("cache")/theme-picker/` for later sessions. Theme script timestamps, plugin locks, UI/highlight/sampler source, Neovim version, and background preference invalidate cached data. Run `:ThemePaletteRefresh` after changing theme setup options or dependent theme modules that are not tracked by those inputs. Existing saved selections are retained. Snacks loads at startup so its dashboard and big-file hooks can observe the first buffer.

Editor options also use an explicit `config.options.setup(reload)` entry point. On reload, language-specific local options are retained while the global defaults refresh. The shared scroll margin is owned by `config/options.lua`; plugin attachment does not replace it.

Shared visual preferences live in `lua/config/ui.lua`: `border`, `spacing`, and `icons`. Semantic colors resolve from the active theme, with separate light/dark fallbacks; Oil Git signs and statusline accents follow colorscheme changes. Use `:reload` to refresh editor defaults, diagnostic icons, and semantic highlights. Restart Neovim for border or spacing changes captured by already-loaded plugin options.

## Plugin notes

Neovim 0.12 provides native LSP on-type formatting (`vim.lsp.on_type_formatting.enable()`), which is opt-in and requires server support. Conform remains responsible for format-on-save, external formatter selection, and multi-step formatting such as Ruff fixes followed by Ruff formatting. Native `vim.pack` is available, but this configuration uses Lazy for dependency ordering, loading triggers, build hooks, and its management UI.

Blink and LuaSnip remain unloaded until `InsertEnter` or `CmdlineEnter`; `editor/lsp/capabilities.lua` advertises the completion capabilities before servers initialize. A regression check compares that contract with the pinned Blink implementation when dependencies change.

Completion, snippets, and autopairs each have a single plugin specification. Importing `features.snippets` does not configure LuaSnip; its explicit `setup()` installs loaders and cleanup when LuaSnip loads. Session lifecycle state stays in `editor.sessions`; its private store handles atomic bundles and legacy files without exposing filesystem details to callers.

Statusline environment and kernel labels are cached per buffer. Buffer/project
changes, focus changes, terminal exits, and `NotebookKernelChanged` events
schedule updates; redraws only read strings. Kernel labels come from the Lua
notebook state without starting a Python host or issuing RPC. Lualine keeps its
normal event refreshes, with a one-second idle refresh.

The bridge interpreter is selected from `stdpath("data")/notebook-python/bin/python`,
the former `python-host` environment when present, then Python on PATH. It needs
only `jupyter-client`. Execution uses the selected kernelspec or a discovered
project virtual environment with `ipykernel`. There is no `pynvim` requirement.
