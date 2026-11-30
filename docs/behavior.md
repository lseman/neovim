# Runtime behavior

Shortcuts are listed in [KEYMAPS.md](../KEYMAPS.md); the Lua definitions are authoritative.

## Projects and tools

- `:RootInfo` explains the selected project root and candidates. `:ProjectRoot /path/to/project` sets a tab override; `:ProjectRoot!` clears it. A `vim.b.project_root` override takes priority. Otherwise the most specific enclosing LSP workspace, project marker, or Python environment wins; Copilot is ignored. Symlinks are resolved, new files work, and no command changes cwd. Customize `vim.g.project_root_markers` and `vim.g.project_root_lsp_ignore` if needed.
- File search, project grep, Harpoon lists, Python execution, and project terminals share that root. `<leader>ff` / `<leader>fF` search project/cwd; `<leader>sg` / `<leader>sG` grep project/cwd; `<leader>ft` / `<leader>fT` open project/cwd terminals. Harpoon stores absolute paths, and existing relative entries in the project's list are migrated when the list is used.
- `:ToolsInfo` lists configured language servers and formatters, executable paths, project environment providers, and missing tools. `:ToolsInstall` installs missing selected tools through Mason. LSP launches, formatters, and tool reporting share executable resolution: project Python environments and `node_modules/.bin` take priority. An available formatter fallback satisfies its chain; Biome is selected for formatting only when project configuration exists. `:ConfigHealth` uses the same inventory and source project context, distinguishing missing selected tools, optional fallbacks, and system toolchains. `gofmt` comes from the Go toolchain and must be installed separately. Installation is explicit; these commands do not start language servers.
- Oil and Snacks file renames advertise LSP file-operation support, allowing capable servers to update imports before the rename and receive a notification afterward. Oil keeps resulting edits unsaved for review. Support depends on the server.
- Mason installs the configured tool list; `vim.lsp.enable` owns server activation. Folding switches between LSP and Tree-sitter as clients attach and detach, including multiple windows.

## Explorer at startup

The explorer sidebar opens with Neovim, rooted at the project (or at the directory argument), while focus stays on the file or dashboard. A restored session decides instead: a sidebar closed at exit stays closed. It stays closed for commit and rebase messages, files under `.git/` or a temporary directory, diffs, piped input, the man pager, and headless runs. Quitting the last editing window also closes the sidebar, so `<leader>qq`, `:q`, and `:wq` leave Neovim; a refused or cancelled quit restores it, and so does a session restore. `Ctrl-Q` quits from the tree and its search box too; other pickers keep it for sending results to the quickfix list. Disable it with `vim.g.explorer_on_startup = false`, or for one run with `nvim --cmd 'let g:explorer_on_startup = v:false'`.

## Explorer drag and drop

In the Snacks explorer (`<C-e>` or `<leader>e`), drag a file or folder onto a folder, or onto a file to use its folder, and confirm; the default answer is **No**. Dragging one entry of a `<Tab>` selection moves the whole selection. A drop is refused without moving anything if a destination already exists, a folder would move into itself, or an affected buffer has unsaved changes. Open buffers follow their files, and language servers that support file renames can update imports (edits to other files stay unsaved). The explorer's `m` and `r` keys use Snacks' own rename and do not make these checks.

## Large buffers

`:BufferInfo` explains shared content limits: 1 MiB, more than 20,000 lines, or average line length above 1,000 bytes restrict LSP attachment, completion, formatting, folding, and persistent undo. Tree-sitter highlighting and folding share a lower 200 KiB threshold; LSP folding remains available below the general resource limits. The policy measures displayed content, including converted notebooks, without replacing filetypes. Guards recover when content shrinks, including hidden buffers; enabled language servers reattach or restart. Window folding is restored when switching buffers, with independent state for splits. Content changes are coalesced over 200 ms.

## Formatting and saving

- `:FormatInfo` reports the root, selected formatter executable, availability, and skip reasons. Save, manual (`:Format` / `<leader>fm`), and range (`:FormatRange`) share resource guards and formatter fallback policy. Autoformat toggles and SQL/Terraform exclusions apply only to saving, where they also cover trailing-whitespace trimming. Trimming additionally leaves Markdown, Quarto, diff/patch, and mail buffers alone and honors `trim_trailing_whitespace = false` in `.editorconfig`. Bang on manual/range commands bypasses size/vendor guards, while utility and unmodifiable buffers stay protected. Python uses Ruff with no LSP formatting fallback in every mode.
- `:FormatDisable` / `:FormatEnable` control global format-on-save. Their bang forms change only the current buffer; formatting runs only when both scopes permit it.
- Saving a normal file creates missing parent directories. Help, man, quickfix, health, and similar utility windows are unlisted and close with `q`. Uncounted `j`/`k` follow wrapped display lines; counted motions retain physical-line behavior. `]e` / `[e` navigate errors only and accept counts.

## Clipboard, history, and cursor position

Yanks use the system clipboard (`unnamedplus`). Local sessions use the provider Neovim detects, such as `wl-copy`; SSH sessions (`SSH_TTY` or `SSH_CONNECTION`) use OSC52 through the terminal, which may ask permission before a paste. Restart Neovim after the environment changes. Command and search history keep 10000 entries. Reopening a file restores its last cursor position, except in commit and rebase messages.

## Buffers and tabs

- Buffers belong to tabs where they have been opened or visited, in visit order. New tabs start with their visible buffers; `:tab split` shares its source buffer. Tab/Shift-Tab, Ctrl-]/Alt-[, Ctrl-1–9, the Lualine buffer list, `,`, and `<leader>fb` follow that tab's membership. Utility buffers are excluded from navigation. `<leader>fB` opens the global **All Buffers** picker to bring a buffer into the current tab.
- `<leader>bd`, `<leader>bD`, and deletion inside the tab's buffer picker preserve buffers owned by another tab. Closing a tab-private modified buffer is refused until it is saved; closing other buffers never forces away changes. Direct `:bdelete` / `:bwipeout` and deletion from **All Buffers** retain Neovim's global behavior. Membership survives `:reload`; closing a tab leaves its hidden buffers available through **All Buffers**.

## Sessions

Starting Neovim without arguments, or on a folder (`nvim path/`), restores that project's session and saves it again on exit. Sessions are keyed by project root and Git branch, so another branch has its own. A folder start with no session shows the dashboard and the explorer. Set `vim.g.workspace_session_autorestore = false` to restore only on request.

Other starts never overwrite a saved session on their own: editing named files, commit messages, diffs, pipes, and other borrowed editor starts leave autosave off. `:SessionSave` saves anyway and turns autosave on; `:SessionLoad` / `<leader>ss`, `:SessionSelect` / `<leader>sS`, and `:SessionLast` / `<leader>sL` restore on request. `:SessionStop` / `<leader>sX` disables autosave until an explicit save or restore. A failed automatic restore also disables it, keeping the saved session. Headless runs skip autosave unless `vim.g.workspace_session_autosave = true`; set it to `false` to disable automatic saving globally.

The session records the layout as it is at exit. Quitting windows one at a time saves only what remains, so use `Ctrl-Q` or `<leader>qQ` to keep every tab and split.

Sessions atomically bundle native session commands with tab metadata, preserving tabs, splits, folds, named buffers (including hidden tab membership), project-root overrides, and the explorer: which tabs show it, its width and hidden/ignored filters, the expanded folders, and the split sizes beside it under `stdpath("state")/workspace-sessions/`. They do not save unsaved text, terminal processes, or notebook kernels. Restoration refuses while normal buffers contain unsaved changes. A folder start saves under that folder's project; otherwise the first opened project is used, and `:ProjectRoot` updates it. The explorer always expands the folders leading to the current file.

Simultaneous session saves use independent staging files and publish one complete snapshot; the last successful writer wins. A failed save retains the previous snapshot. Older native `.vim` sessions with JSON sidecars remain readable.

## Python and notebooks

- Python runs, Ruff formatters, Jupytext conversion, Quarto render/preview, and Basedpyright interpreter selection resolve their project environment explicitly. Buffer switches do not change Neovim's `PATH` or `VIRTUAL_ENV`; the inherited environment remains the fallback. Python terminals are reused per project/environment, and history/repeat retain the original execution context. Restart an existing LSP client after changing its project environment; the remote Python plugin host stays separate.
- Notebook navigation and the cell picker share the same executable-fence parser, excluding illustrative fences and nested examples. Kernel startup and restart retain the source buffer/cursor, match exact kernel IDs, and cancel stale work after edits or buffer deletion.
- `:PyRunSelection` accepts explicit line ranges; visual selections use Neovim's region extraction. Python code and paths are escaped before reaching the shell. `:PyRunArgs` accepts shell argument syntax.

Molten state is saved separately for each notebook path. To recover a save from the older filename-based layout, open the original notebook and run `:MoltenStateLoad!`, then run `:MoltenStateSave` to save it under the new name.

## LSP, selection, and navigation

LSP action shortcuts are buffer-local and appear only when an attached server supports the action. Neovim's `grn`, `gra`, `grr`, `gri`, `grt`, and `grx` defaults are removed so that `gr` (references) responds immediately; use `<leader>rn`, `<leader>ca`, `gr`, `gI`, `<leader>D`, and `<leader>cx` (code lens). Capabilities combine across servers and refresh on attach, detach, and dynamic registration. User buffer-local replacements survive refreshes. Diagnostic navigation (`[d`, `]d`) and `<leader>dl` remain available without an LSP client.

Syntax selection uses Neovim 0.12 defaults: `van` selects a node, Visual `an` expands, and `in` shrinks. `]n` / `[n` move between nodes; `]N` / `[N` extend to siblings. Visual `<C-Space>` expands to a parent node. Function/class text objects (`af`, `if`, `ac`, `ic`) remain available. `<leader>tn` creates a new tab.

Quickfix (`[q` / `]q`) and location-list (`[l` / `]l`) navigation honor counts. Ctrl-Q checks all normal buffers for unsaved changes before confirming a full exit. Python terminal actions preserve the source window when `focus_terminal = false` and leave terminal windows that were repurposed for editing alone.

## Configuration commands

- `:ConfigHealth` (or `:checkhealth config`) checks configuration dependencies without loading optional plugins. `:HealthCheck` remains an alias.
- Type `:reload` (expands to `:Reload`) to reload shared UI preferences, editor options, mappings, autocommands, diagnostics, highlights, and workflow commands. `:Rconf` remains an alias; scripts can call `vim.cmd.Reload()`. It preserves terminals and Python history, removes obsolete owned mappings, and leaves mappings replaced by other owners alone. Restart Neovim after changing plugin specs, providers, or helper implementations.
