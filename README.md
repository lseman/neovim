# Neovim configuration

Personal Neovim setup for code, Markdown, and Jupyter notebooks. Space is the leader; comma is the local leader. The default colorscheme is `ayu-mirage`.

## Requirements

- Neovim 0.12+ (the completion setup uses native LSP inline completion).
- Git for plugin installation; a Nerd Font for icons.
- Tree-sitter CLI and a C compiler for parsers; Cargo for Blink's native completion library.
- Language servers and formatters for the languages you use. See `lua/config/tools.lua`, `after/lsp/`, and `lua/plugins/lsp/conform.lua` for the configured tools.
- Direct notebook execution needs Python with `jupyter-client` and an installed Jupyter kernel. No Neovim Python provider, Jupytext conversion, or Quarto CLI is required.
- Optional: `lazygit` for the Git interface.

Start `nvim` to bootstrap lazy.nvim and install missing plugins. The committed `lazy-lock.json` records plugin revisions. Updates are not checked automatically; run `:Lazy check`. Use `:Lazy` to inspect plugins and `:checkhealth` to diagnose missing dependencies.

For notebooks, run `:NotebookSetup` and accept the install prompt. The first
execution also offers setup when Jupyter dependencies are missing. Setup uses
a dedicated environment under Neovim's data directory; project kernels get a
separate prompt if their Python environment needs `ipykernel`. Run the cell again
after installation. Opening a notebook does not install packages or execute code.

To create the notebook environment manually from the configuration root:

```sh
bridge=~/.local/share/nvim/notebook-python
uv venv "$bridge"
uv pip install --python "$bridge/bin/python" -r tests/integration/requirements.in
```

## Configured stack

| Area | Components |
| --- | --- |
| UI and search | Snacks dashboard, pickers, explorer and terminal; Which-key; Lualine; Ayu |
| Navigation | Oil, Harpoon, Flash |
| Editing | Treesitter, mini.surround, mini.map, Grug Far, TODO comments, render-markdown, Nabla, Kulala |
| Completion | blink.cmp, LuaSnip, nvim-autopairs |
| Language tooling | nvim-lspconfig, Mason, lazydev, Conform; local rename/signature helpers |
| AI | Copilot through native LSP inline completion |
| Git | Gitsigns and Snacks Git/Lazygit integrations |
| Notebooks | Local notebook.nvim: direct `.ipynb` rendering, cell editing, and Jupyter execution |

The local [notebook.nvim](local/notebook.nvim/README.md) plugin opens `.ipynb`
files directly, renders their cells and saved outputs, and executes code through
its own Jupyter kernel bridge. Open a notebook normally or use
`:NotebookOpen /path/to/notebook.ipynb`. Jupytext conversion has been removed; opening
and running `.ipynb` files does not require Quarto, Molten, or Magma.
In the notebook view, Enter edits a cell and Shift+Enter applies, runs, and advances.
Space `m?` opens notebook actions, Space `mc` groups cell operations, and
Space `mu`/`mU` undo/redo notebook edits. Space `mn` searches cells and headings.
Notebook drafts, cursor position, and collapsed state recover locally without
running code; changed files get a recovery comparison and separate export. F1–F12 and clipboard shortcuts keep
their existing behavior.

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

Surround editing: `gsaiw"` quotes a word, `gsr"'` changes quotes, and `gsd'` removes them.
Leader groups: `f` files, `b` buffers, `c` code, `d` diagnostics, `s` search, `r` replace, `g` Git, `t` tabs, `T` terminals, `S` sessions, `?` help.
F1–F12 and familiar editing/clipboard shortcuts retain their existing behavior.
See the [shortcut migration table](docs/architecture.md#shortcut-organization) for moved bindings.

## Documentation

- [Architecture](docs/architecture.md): where code belongs, how to add plugins, startup and reload.
- [Runtime behavior](docs/behavior.md): projects, formatting, buffers, sessions, and notebooks.
- [Keymaps](KEYMAPS.md): regenerate with `:KeymapsExport KEYMAPS.md`.
- [Tests](tests/README.md): what the checks cover and how to run them.

## Validation

Run `stylua --check .` (StyLua 2.3.1 with LuaJIT syntax) and `tests/run`. Keep local backup copies under the ignored `backups/` directory; Git history retains older configuration versions.
