# Neovim configuration

Personal Neovim setup for code, Markdown, and Jupyter notebooks, with project-aware tools, saved workspaces, and direct `.ipynb` editing.

**Leader:** Space · **Local leader:** comma · **Theme:** `ayu-mirage`

[Getting started](#getting-started) · [Daily use](#daily-use) · [Notebooks](#notebooks) · [Configuration](#configuration) · [Validation](#validation)

## Requirements

- Neovim 0.12+ (the completion setup uses native LSP inline completion).
- Git for plugin installation; a Nerd Font for icons.
- Tree-sitter CLI and a C compiler for parsers; Cargo for Blink's native completion library.
- Language servers and formatters for the languages you use. See `lua/editor/tools/catalog.lua`, `after/lsp/`, and `lua/plugins/lsp/conform.lua` for the configured tools.
- Direct notebook execution needs Python with `jupyter-client` and an installed Jupyter kernel. No Neovim Python provider, Jupytext conversion, or Quarto CLI is required.
- Recommended: `rg` for project search and `fd` for file search.
- Optional: `lazygit` for the Git interface.

## Getting started

Place this checkout in Neovim's configuration directory (`~/.config/nvim` on
macOS and Linux, or `$XDG_CONFIG_HOME/nvim` when set). Move any existing
configuration aside first.

1. Start `nvim`. It bootstraps lazy.nvim and installs missing plugins. The first launch also provisions configured Tree-sitter parsers.
2. Run `:ConfigHealth` to check dependencies, then `:ToolsInfo` to inspect language servers and formatters for your project. Use `:ToolsInstall` to install missing managed tools.
3. Open a project with `nvim /path/to/project/`, or a file with `nvim /path/to/file`.
4. Press Space to explore shortcut groups, or `<leader>?s` for the shortcut cheatsheet.

The committed [lazy-lock.json](lazy-lock.json) records plugin revisions. Use
`:Lazy` to inspect plugins and `:Lazy check` to check for updates; automatic
update checks are disabled. Run `:checkhealth` for plugin-specific diagnostics.

## Daily use

Start on a project directory to restore its saved workspace. Sessions are scoped
to project root and Git branch. Starting with a named file leaves session autosave
off until you explicitly save or restore a session. Sessions preserve layout and
buffer membership; they do not store unsaved text or running processes.

| Workflow | Shortcut or command |
| --- | --- |
| Browse shortcuts | Space, or `<leader>?s` |
| Switch buffers in the current tab | Tab / Shift+Tab |
| Format the current buffer | `<leader>cf` or `:Format` |
| Explain formatter selection | `:FormatInfo` |
| Run a project task | `<leader>jt` or `:Task` |
| Pick / repeat / stop a task | `<leader>jp` / `<leader>jr` / `<leader>jx` |
| Reopen the current project’s task output | `<leader>jq` or `:TaskOutput` |
| Run notebook cells before / from the current cell | `:NotebookRunAbove` / `:NotebookRunBelow` |
| Run the current Python file | `<leader>pr` |
| Save / restore a workspace | `<leader>Ss` / `<leader>Sl` |
| Reload preferences and mappings | `:reload` |

Surround editing: `gsaiw"` quotes a word, `gsr"'` changes quotes, and `gsd'` removes them.

Leader groups include `f` files, `b` buffers, `c` code, `d` diagnostics, `s` search,
`r` replace, `g` Git, `j` tasks, `p` Python, `m` notebooks, `t` tabs, `T` terminals,
`S` sessions, and `?` help. F1–F12 and familiar editing/clipboard shortcuts retain
their existing behavior. See [all keymaps](KEYMAPS.md) and the
[shortcut migration table](docs/architecture.md#shortcut-organization).

### Python language tools

`ty` provides type checks, completion, hover and navigation for Python files and
cross-cell analysis in notebooks. Ruff handles linting and formatting. Run
`:ToolsInfo` to see which executables Neovim found, or `:ToolsInstall` to
install missing tools via Mason. Project-local binaries take priority.

Use `:TaskRun python:ty:check` for project-wide type checking in a Python project.
Space `jq` reopens the results.

### Rust

rust-analyzer checks with Clippy, and rustfmt formats on save. If `:ToolsInfo` reports
`rust-analyzer` as missing, run `rustup component add rust-analyzer` or `:ToolsInstall`.

### Python tests

Space `pn` runs the pytest function, method, or class at the cursor, and Space `pN`
runs the file. Space `Dt` debugs the test at the cursor. Tests use the project's
interpreter, which needs `pytest`.

### C, C++, and Rust debugging

These use GDB's built-in debug adapter (GDB 14 or newer), with no extra adapter to
install. Space `Dc` offers to launch an executable, launch it with arguments, or
attach to a process. Build with debug symbols first. In CMake projects, `:CMakeDebug`
builds the selected target and starts the debugger.

### Python debugging

Open a saved Python file. Press Space `Db` on a line to toggle a breakpoint,
then Space `Dc` to launch or continue. The program runs with the project's
Python interpreter and working directory. The debug adapter uses
`vim.g.debugpy_python` if set, then the managed notebook Python if it contains
`debugpy`, then project Python. If needed, install `debugpy` in the selected
adapter environment. The debugger loads on first use.

| While paused | Space followed by |
| --- | --- |
| Step over / into / out | `Dn` / `Di` / `Do` |
| Toggle variables / watch expression under cursor | `Dv` / `Dw` |
| Inspect expression / toggle REPL | `Dh` / `Dr` |
| Run to cursor / conditional breakpoint | `DC` / `DB` |
| Go to calling / called frame | `Du` / `Dd` |
| Repeat last debug session | `Dl` |
| End session | `Dx` |

### Project tasks

Space `jp` lists configured and discovered tasks. Space `jh` searches recent commands
for the current project and reruns the selected command. See [task discovery and
history](docs/behavior.md#project-tasks-and-file-recovery) for supported files and tools.

## Notebooks

Use `:NotebookVariables` to inspect the idle Python kernel and copy a variable
name. Use `:NotebookHistory` to jump to a recent execution. Both are also
available in `:NotebookActions` when applicable.

Open an `.ipynb` file normally or run `:NotebookOpen /path/to/notebook.ipynb`.
The local [notebook.nvim](local/notebook.nvim/README.md) plugin displays cells
and saved outputs directly. Opening a notebook does not install packages or
execute code.

To enable execution, run `:NotebookSetup` and accept the install prompt. Setup
creates a dedicated Python environment under Neovim's data directory; project
kernels get a separate prompt if their environment needs `ipykernel`. The first
execution checks dependencies in the background and offers setup if needed. Run the cell again
after installation. Execution uses `jupyter-client` and a Jupyter kernel; no
Neovim Python provider, Jupytext conversion, or Quarto CLI is required.

| Action | Shortcut |
| --- | --- |
| Edit a cell | Enter |
| Apply, run, and advance | Shift+Enter |
| Open notebook actions | `<leader>m?` |
| Browse cell operations | `<leader>mc` |
| Undo / redo notebook edits | `<leader>mu` / `<leader>mU` |
| Search cells and headings | `<leader>mn` |

Drafts, cursor position, and collapsed state recover locally without running
code. Changed files get a recovery comparison and separate export. See the
[notebook guide](local/notebook.nvim/README.md) for kernel controls and limitations.

## Configured stack

| Area | Components |
| --- | --- |
| UI and search | Snacks dashboard, pickers, explorer and terminal; Which-key; Lualine; Ayu |
| Navigation | Oil, Harpoon, Flash |
| Editing | Treesitter, mini.surround, mini.map, Grug Far, TODO comments, render-markdown, Nabla, Kulala |
| Completion | blink.cmp, LuaSnip, nvim-autopairs |
| Language tooling | nvim-lspconfig, Mason, lazydev, Conform; local rename/signature helpers |
| Debugging | nvim-dap with debugpy and GDB |
| AI | Copilot through native LSP inline completion |
| Git | Gitsigns and Snacks Git/Lazygit integrations |
| Notebooks | Local notebook.nvim: direct `.ipynb` rendering, cell editing, and Jupyter execution |

## Everyday commands

| Command | Purpose |
| --- | --- |
| `:ConfigHealth` | Check configuration dependencies |
| `:NotebookSetup` | Check and install the Jupyter notebook runtime with confirmation |
| `:ToolsInfo` / `:ToolsInstall` | Inspect or install language servers and formatters |
| `:RootInfo` / `:ProjectRoot` | Explain or override the project root |
| `:FormatInfo`, `:FormatDisable`, `:FormatEnable` | Inspect or toggle formatting |
| `:Task` / `:TaskRun` / `:TaskPick` | Run a shell command or named project task |
| `:TaskRepeat` / `:TaskStop` | Repeat the saved project command or cancel its running task |
| `:BufferInfo` | Explain large-buffer limits |
| `:SessionLoad` / `:SessionSelect` | Restore a saved workspace |
| `:reload` | Reload preferences, mappings, and commands |
| `<leader>?s` | Open the shortcut cheatsheet |

## Configuration

| Change | Location |
| --- | --- |
| Editor defaults and clipboard | [lua/config/options.lua](lua/config/options.lua) |
| Global shortcuts | [lua/config/keymaps/](lua/config/keymaps/) |
| Plugins, grouped by purpose | [lua/plugins/](lua/plugins/) |
| Language servers and tool inventory | [after/lsp/](after/lsp/), [lua/editor/tools/catalog.lua](lua/editor/tools/catalog.lua) |
| Formatters | [lua/plugins/lsp/conform.lua](lua/plugins/lsp/conform.lua) |
| Startup order and reload | [runtime.lua](lua/config/runtime.lua), [reload.lua](lua/config/reload.lua) |
| Buffers, tasks, and workspaces | [buffers/](lua/editor/buffers/), [tasks/](lua/editor/tasks/), [sessions/](lua/editor/sessions/) |
| Python and notebook integration | [python/](lua/features/python/), [notebook/](lua/features/notebook/) |

Use `:reload` after changing preferences, mappings, or commands. Restart Neovim
for plugin graph changes, module moves, or changes to stateful editor code. Keep local backup copies under the ignored `backups/`
directory; Git history retains older configuration versions.

## Documentation

- [Architecture](docs/architecture.md): where code belongs, how to add plugins, startup and reload.
- [Runtime behavior](docs/behavior.md): projects, formatting, buffers, sessions, and notebooks.
- [Keymaps](KEYMAPS.md): regenerate with `:KeymapsExport KEYMAPS.md`.
- [Tests](tests/README.md): what the checks cover and how to run them.

## Validation

From the configuration root:

```sh
stylua --check .
tests/run
tests/run --startup
```

Use StyLua 2.3.1 with LuaJIT syntax. Startup checks require the complete locked
plugin graph. The separate notebook smoke test also needs a provisioned Python
bridge and kernel; see [test setup and commands](tests/README.md).

GitHub Actions runs formatting, regressions, startup checks, and the real-kernel
notebook smoke test on pushes and pull requests.
