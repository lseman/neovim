# Neovim configuration

Personal Neovim setup for code, Markdown, and Quarto/Jupyter notebooks. Space is the leader; comma is the local leader. The default colorscheme is `ayu-mirage`.

## Requirements

- Neovim 0.12+ (the completion setup uses native LSP inline completion).
- Git for plugin installation; a Nerd Font for icons.
- Language servers and formatters for the languages you use. See `lua/config/tools.lua`, `after/lsp/`, and `lua/plugins/lsp/conform.lua` for the configured tools.
- Notebook workflows additionally need Python with `pynvim`, Jupyter kernels, and Jupytext; rendering Quarto documents needs the Quarto CLI.
- Optional: `lazygit` for the Git interface.

Start `nvim` to bootstrap lazy.nvim and install missing plugins. The committed `lazy-lock.json` records plugin revisions. Updates are not checked automatically; run `:Lazy check`. Use `:Lazy` to inspect plugins and `:checkhealth` to diagnose missing dependencies.

For notebooks, create the dedicated Python host from the configuration root:

```sh
host=~/.local/share/nvim/python-host
uv venv "$host"
uv pip install --python "$host/bin/python" -r tests/integration/requirements.in
rm -f ~/.local/state/nvim/python-host.txt   # forget a previously selected host
```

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

## Everyday commands

| Command | Purpose |
| --- | --- |
| `:ConfigHealth` | Check configuration dependencies |
| `:ToolsInfo` / `:ToolsInstall` | Inspect or install language servers and formatters |
| `:RootInfo` / `:ProjectRoot` | Explain or override the project root |
| `:FormatInfo`, `:FormatDisable`, `:FormatEnable` | Inspect or toggle formatting |
| `:BufferInfo` | Explain large-buffer limits |
| `:SessionLoad` / `:SessionSelect` | Restore a saved workspace |
| `:reload` | Reload preferences, mappings, and commands |
| `<leader>fc` | Open the shortcut cheatsheet |

## Documentation

- [Architecture](docs/architecture.md): where code belongs, how to add plugins, startup and reload.
- [Runtime behavior](docs/behavior.md): projects, formatting, buffers, sessions, and notebooks.
- [Keymaps](KEYMAPS.md): regenerate with `:KeymapsExport KEYMAPS.md`.
- [Tests](tests/README.md): what the checks cover and how to run them.

## Validation

Run `stylua --check .` (StyLua 2.3.1 with LuaJIT syntax) and `tests/run`. Keep local backup copies under the ignored `backups/` directory; Git history retains older configuration versions.
