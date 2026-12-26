# Runtime behavior

Shortcuts are listed in [KEYMAPS.md](../KEYMAPS.md); the Lua definitions are authoritative.

## Projects and tools

- `:RootInfo` explains the selected project root and candidates. `:ProjectRoot /path/to/project` sets a tab override; `:ProjectRoot!` clears it. A `vim.b.project_root` override takes priority. Otherwise the most specific enclosing LSP workspace, project marker, or Python environment wins; Copilot is ignored. Symlinks are resolved, new files work, directory paths are searched from inside the directory, and no command changes cwd. Customize `vim.g.project_root_markers` and `vim.g.project_root_lsp_ignore` if needed.
- File search, project grep, Harpoon lists, Python execution, and project terminals share that root. `<leader>ff` / `<leader>fF` search project/cwd; `<leader>sg` / `<leader>sG` grep project/cwd; `<leader>Tt` / `<leader>TT` open project/cwd terminals. Harpoon stores absolute paths, and existing relative entries in the project's list are migrated when the list is used.
- `:ToolsInfo` lists configured language servers and formatters, executable paths, project environment providers, and missing tools. `:ToolsInstall` installs missing selected tools through Mason. LSP launches, formatters, and tool reporting share executable resolution: project Python environments and `node_modules/.bin` take priority. An available formatter fallback satisfies its chain; Biome is selected for formatting only when project configuration exists. `:ConfigHealth` uses the same inventory and source project context, distinguishing missing selected tools, optional fallbacks, and system toolchains. `gofmt` comes from the Go toolchain and must be installed separately. Installation is explicit; these commands do not start language servers.
- Oil and Snacks file renames advertise LSP file-operation support, allowing capable servers to update imports before the rename and receive a notification afterward. Oil keeps resulting edits unsaved for review. Support depends on the server.
- Mason installs the configured tool list; `vim.lsp.enable` owns server activation. Folding switches between LSP and Tree-sitter as clients attach and detach, including multiple windows.

Terminal resizing uses Neovim's native layout behavior and does not force splits to equal sizes. Neovim leaves Kitty padding and margins under Kitty's control. `:TSContextRefresh` (or `:CtxRefresh`) rebuilds an enabled context display; it keeps a disabled display disabled. Git `[c`/`]c` use native diff navigation in diff windows and counted Git hunk navigation elsewhere, leaving notebook cell navigation alone.

Snippet-loader failures report the loader, load stage or custom path, and underlying error once per distinct error during the session. Missing unconfigured loaders remain optional; an explicitly configured missing loader produces a warning.

## Explorer at startup

The explorer sidebar reopens only when the restored workspace saved it as open, with its root, width, filters, and expanded folders. A closed sidebar stays closed. New workspaces, sessions without explorer state, and starts that edit named files leave it closed; open it with `<leader>e` or Ctrl-E. Quitting the last editing window also closes the sidebar, so `<leader>qq`, `:q`, and `:wq` leave Neovim; a refused or cancelled quit restores it, while the saved session still records that it was open before quitting. `Ctrl-Q` quits from the tree and its search box too; other pickers keep it for sending results to the quickfix list.

## Explorer drag and drop

In the Snacks explorer (`<C-e>` or `<leader>e`), drag a file or folder onto a folder, or onto a file to use its folder, and confirm; the default answer is **No**. Dragging one entry of a `<Tab>` selection moves the whole selection. A drop is refused without moving anything if a destination already exists, a folder would move into itself, or an affected buffer has unsaved changes. Open buffers follow their files, and language servers that support file renames can update imports (edits to other files stay unsaved). The explorer's `m` and `r` keys use Snacks' own rename and do not make these checks.

## Large buffers

`:BufferInfo` explains shared content limits: 1 MiB, more than 20,000 lines, or average line length above 1,000 bytes restrict LSP attachment, completion, formatting, folding, and persistent undo. Tree-sitter highlighting and folding share a lower 200 KiB threshold; LSP folding remains available below the general resource limits. The policy measures displayed content, including converted notebooks, without replacing filetypes. Guards recover when content shrinks, including hidden buffers; enabled language servers reattach or restart. Window folding is restored when switching buffers, with independent state for splits. Content changes are coalesced over 200 ms.

## Formatting and saving

- `:FormatInfo` reports the root, selected formatter executable, availability, and skip reasons. Save, manual (`:Format` / `<leader>cf`), and range (`:FormatRange`) share resource guards and formatter fallback policy. Autoformat toggles and SQL/Terraform exclusions apply only to saving, where they also cover trailing-whitespace trimming. Trimming additionally leaves Markdown, Quarto, diff/patch, and mail buffers alone and honors `trim_trailing_whitespace = false` in `.editorconfig`. Bang on manual/range commands bypasses size/vendor guards, while utility and unmodifiable buffers stay protected. Python uses Ruff with no LSP formatting fallback in every mode.
- `:FormatDisable` / `:FormatEnable` control global format-on-save. Their bang forms change only the current buffer; formatting runs only when both scopes permit it.
- Saving a normal file creates missing parent directories. Help, man, quickfix, health, and similar utility windows are unlisted and close with `q`. Uncounted `j`/`k` follow wrapped display lines; counted motions retain physical-line behavior. `]e` / `[e` navigate errors only and accept counts.

Neovim keeps a temporary backup until a write succeeds (`writebackup`), then removes it; permanent backup copies remain disabled. Persistent undo remains enabled for ordinary buffers.

## Clipboard, history, and cursor position

Yanks use the system clipboard (`unnamedplus`). Local sessions use the provider Neovim detects, such as `wl-copy`; SSH sessions (`SSH_TTY` or `SSH_CONNECTION`) use OSC52 through the terminal, which may ask permission before a paste. Restart Neovim after the environment changes. Command and search history keep 10000 entries. Reopening a file restores its last cursor position, except in commit and rebase messages.

## Buffers and tabs

- Buffers belong to tabs where they have been opened or visited, in visit order. New tabs start with their visible buffers; `:tab split` shares its source buffer. Tab/Shift-Tab, Ctrl-]/Alt-[, Ctrl-1–9, the Lualine buffer list, `,`, and `<leader>bb` follow that tab's membership. Utility buffers are excluded from navigation. `<leader>bB` opens the global **All Buffers** picker to bring a buffer into the current tab.
- `<leader>bd`, `<leader>bD`, and deletion inside the tab's buffer picker preserve buffers owned by another tab. Closing a tab-private modified buffer is refused until it is saved; closing other buffers never forces away changes. Direct `:bdelete` / `:bwipeout` and deletion from **All Buffers** retain Neovim's global behavior. Membership survives `:reload`; closing a tab leaves its hidden buffers available through **All Buffers**.

## Sessions

Starting Neovim without arguments, or on a folder (`nvim path/`), restores that project's session and saves it again on exit. Sessions are keyed by project root and Git branch, so another branch has its own. A folder start with no session shows the dashboard and leaves the explorer closed. Set `vim.g.workspace_session_autorestore = false` to restore only on request.

Other starts never overwrite a saved session on their own: editing named files, commit messages, diffs, pipes, and other borrowed editor starts leave autosave off. `:SessionSave` saves anyway and turns autosave on; `:SessionLoad` / `<leader>Sl`, `:SessionSelect` / `<leader>Sf`, and `:SessionLast` / `<leader>SL` restore on request. `:SessionStop` / `<leader>Sx` disables autosave until an explicit save or restore. Restoring a different branch with `:SessionLast` or `:SessionSelect` pauses autosave until you run `:SessionSave` or restore the current branch. A failed automatic restore also disables it, keeping the saved session. Headless runs skip autosave unless `vim.g.workspace_session_autosave = true`; set it to `false` to disable automatic saving globally.

The session records the layout as it is at exit. Quitting windows one at a time saves only what remains, so use `Ctrl-Q` or `<leader>qQ` to keep every tab and split.

Sessions atomically bundle native session commands with tab metadata, preserving tabs, splits, folds, named buffers (including hidden tab membership), project-root overrides, and the explorer: which tabs show it, its width and hidden/ignored filters, the expanded folders, and the split sizes beside it under `stdpath("state")/workspace-sessions/`. They do not save unsaved text, terminal processes, or notebook kernels. Restoration refuses while normal buffers contain unsaved changes. A folder start saves under that folder's project; otherwise the first opened project is used, and `:ProjectRoot` updates it. The explorer always expands the folders leading to the current file.

Simultaneous session saves use independent staging files and publish one complete snapshot; the last successful writer wins. A failed save retains the previous snapshot. Older native `.vim` sessions with JSON sidecars remain readable.

## Python and notebooks

`.ipynb` files open directly through the local `notebook.nvim` plugin, using the
`notebook` filetype and Markdown syntax/rendering. Code, Markdown, math, and saved
outputs are shown without conversion. No Quarto executable is needed for these
files. Use F5/F6 for current/all cells, F7/F8 to navigate, Enter to edit a
cell, `:write` to apply its source, and `:NotebookSave` to save the notebook.
Execution uses its own Jupyter bridge (`jupyter-client` and a kernelspec), not
Molten/Magma. See the [plugin guide](../local/notebook.nvim/README.md) for kernel
controls and current limitations. Jupytext, Quarto, Molten, and Otter are no
longer configured; `.qmd` conversion, preview, and embedded-LSP commands have
been removed.

The `ty` language server checks open files. When ty is available, Ruff leaves
undefined-name checks (F821 and F823) to ty in the editor. Command-line Ruff
and Conform keep their normal project settings. Use `:TaskRun python:ty:check`
to check the whole project with the selected Python environment.

Python runs, Ruff formatters, notebook execution, and ty interpreter
selection resolve their project environment explicitly. Buffer switches do not
change Neovim's `PATH` or `VIRTUAL_ENV`. Python terminals are reused per
project/environment, and history/repeat retain the original execution context.
Restart an existing LSP client after changing its project environment. Notebook
kernels use the nearest project environment automatically; `:NotebookInfo`
shows the selected interpreter. Markdown, math, and images use the native
notebook view, render-markdown, and Snacks image placements.

Notebook output controls are buffer-local: Space `moo` toggles the selected
cell's output, Space `moe` toggles preview limits, Space `mot` opens a full saved
HTML table in a read-only split, and Space `moc` clears cell output. The commands
are `:NotebookOutputToggle[!]` (bang applies to all cells),
`:NotebookOutputExpand`, `:NotebookOutputLimit`, `:NotebookTable [number]`, and
`:NotebookOutputClear`. Visibility changes never alter notebook data. Clearing
output marks the notebook as modified and requires saving. DataFrame table
previews are bounded; the full table view includes all values in the saved HTML,
including row labels and merged headers. Use `zH`/`zL` to scroll horizontally and
`q` to close the table split. Kernels are not started to render or inspect tables.


Enter edits the selected cell in the notebook view. Shift+Enter applies the
current source editor, runs a code cell, and advances without stealing focus
when execution finishes; Markdown cells simply advance. Space `m?` opens the
notebook action picker. Space `mc` groups cell insertion, deletion, duplication,
movement, split/merge, and type conversion. `u`/Ctrl-R in the rendered view (or
Space `mu`/`mU`) undo/redo notebook edits, including source commits and output
clearing; source editors retain native text undo. Structural operations require
idle execution and applied source edits. Editors follow cell identity across
moves, and undo does not rewind the kernel's namespace. Selected/running/error
markers, elapsed time, queue positions, and conservative stale-result hints make
execution state visible without changing saved metadata.

Notebook recovery checkpoints model changes and unapplied source-editor text
under `stdpath("state")/notebook.nvim`; it never writes the original file or
starts a kernel. A single inactive draft restores automatically when the base
notebook is unchanged. Concurrent live editors are excluded. Conflicts and
multiple drafts are handled through `:NotebookRecover`,
`:NotebookRecoveryDiff`, and `:NotebookRecoveryExport [path]`; exports refuse to
overwrite existing files. `:NotebookRecoveryDiscard` removes a selected inactive
draft. `:NotebookReload!` explicitly discards current changes and their
checkpoint. Cursor/source-editor position, collapsed outputs, and logical section
folds persist across reopenings.

Space `mn` opens the notebook outline. `:NotebookOutline` accepts `headings`,
`errors`, and `running` filters; error navigation reveals its output.
`:NotebookFoldSection` / `:NotebookUnfoldSection` fold whole Markdown sections
across following code cells. Folding stays window-local and its options are
restored when leaving the notebook.

## LSP, selection, and navigation

LSP action shortcuts are buffer-local and appear only when an attached server supports the action. Neovim's `grn`, `gra`, `grr`, `gri`, `grt`, and `grx` defaults are removed so that `gr` (references) responds immediately; use `<leader>cr`, `<leader>ca`, `gr`, `gI`, `<leader>cd`, and `<leader>cx` (code lens). Capabilities combine across servers and refresh on attach, detach, and dynamic registration. User buffer-local replacements survive refreshes. Diagnostic navigation (`[d`, `]d`) and `<leader>dl` remain available without an LSP client.

Syntax selection uses Neovim 0.12 defaults: `van` selects a node, Visual `an` expands, and `in` shrinks. `]n` / `[n` move between nodes; `]N` / `[N` extend to siblings. Visual `<C-Space>` expands to a parent node. Function/class text objects (`af`, `if`, `ac`, `ic`) remain available. `<leader>tn` creates a new tab.

Quickfix (`[q` / `]q`) and location-list (`[l` / `]l`) navigation honor counts. Ctrl-Q checks all normal buffers for unsaved changes before confirming a full exit. Python terminal actions preserve the source window when `focus_terminal = false` and leave terminal windows that were repurposed for editing alone.

## Configuration commands

`:reload` refreshes editor defaults while preserving current-buffer indentation, prose wrapping, and other language-specific local options. Global indentation defaults still apply to newly created buffers.

- `:ConfigHealth` (or `:checkhealth config`) checks configuration dependencies without loading optional plugins. `:HealthCheck` remains an alias.
- Type `:reload` (expands to `:Reload`) to reload shared UI preferences, editor options, mappings, autocommands, diagnostics, highlights, and workflow commands. `:Rconf` remains an alias; scripts can call `vim.cmd.Reload()`. It preserves terminals and Python history, removes obsolete owned mappings, and leaves mappings replaced by other owners alone. Restart Neovim after changing plugin specs, providers, or helper implementations.

## Project tasks and file recovery

`:Task <shell command>` runs asynchronously in the current project root. `:Task`
prompts for a command; `:TaskRepeat` repeats the last command for that project,
and `:TaskStop` cancels its running task. Space `jt`, `jr`, `jx`, and `jq`
run, repeat, cancel, and open quickfix output. Commands use Neovim's configured
shell and the invoking buffer's `errorformat` (including native `:compiler`
settings). Output updates in quickfix at most once every 150 ms, with a final update on completion. Output is capped at 10,000 displayed lines and 16,384 bytes per line. Updates target the task’s own list without switching away from another quickfix list.
Lualine shows the current project’s running task and elapsed time (for example, `▶ test · 12s`). Named tasks show their name; shell commands use a shortened label. The indicator updates once per second and clears on completion or cancellation.
Tasks do not save files automatically. Jobs survive `:reload`. The last command and compiler settings for each project are saved privately under `stdpath("state")/tasks` and survive restart; restoring history never executes a command automatically. Only one task per project runs at a time.

Examples: `:Task cargo test`, `:Task cmake --build build`, and, from this
configuration's project, `:Task tests/run`. Configure project-specific commands
and compiler settings in a trusted `.nvim.lua` when useful.

Define named tasks in a trusted project `.nvim.lua`:

```lua
require("editor.tasks").configure({
    test = "pytest -q",
    lint = "ruff check .",
    build = { command = "make", errorformat = "%f:%l:%c: %m" },
})
```

Run `:TaskRun test` (with name completion), or use `:TaskPick` / Space `jp`.

The picker and completion also discover executable `tests/run` and simple
`package.json` script names such as `npm:test` and `npm:build:dev`. The picker
shows each command. Discovery reads the project root without running anything.
Only run tasks in projects you trust. Configured names take precedence.

| Root files | Examples in the picker |
| --- | --- |
| Makefile, makefile, GNUmakefile | `make:build` for a simple literal target |
| justfile, Justfile, .justfile | `just:lint` for a recipe without parameters |
| CMakeLists.txt | `cmake:configure`, `cmake:build`, `cmake:test`, using the `build` directory |
| Cargo.toml | `cargo:check`, `cargo:test`, `cargo:build`, `cargo:fmt`, `cargo:clippy` |
| ty.toml, pyproject.toml, setup.py, setup.cfg, pytest.ini | `python:ty:check`, `python:pytest`, `python:ruff:check`, `python:ruff:format-check` |

Discovery skips Make and Just files over 1 MiB. It does not evaluate includes or
dynamic targets. Cargo and Python suggestions assume the corresponding tools
are installed. Python tasks use the project interpreter.

Space `jh` or `:TaskHistory` offers the 20 most recent distinct commands per
project in this session. Selecting one runs it with its original compiler settings.
Only the last task is stored on disk and offered after a restart.

Use `:TaskOutput` or Space `jq` to return to this project’s latest task list
after a search. With no task yet it opens the current quickfix list. If the
task list has expired, repeat the task to collect fresh output.

Named tasks use the same project root, output limits, repeat history, and
cancellation as shell tasks. Definitions are scoped to the current project root and survive `:reload`;
`configure(definitions, root)` accepts an explicit root when needed. Commands are run exactly as configured and do not save files.

Ordinary files keep swap data under `stdpath("state")/swap`, with full paths
encoded to avoid filename collisions. After a crash, use Neovim's recovery
prompt or `:recover`; `nvim -r` lists available swap files. Swap recovery follows
Neovim's periodic updates, so the very latest edits may be missing. Special
buffers and content restricted by the large-buffer policy do not use swap.
Notebook drafts retain their independent recovery workflow.
