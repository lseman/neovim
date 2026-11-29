# Keymaps

Generated from live Neovim mappings with `:KeymapsExport KEYMAPS.md`.

This snapshot includes global mappings and the current buffer's mappings (filetype: `none`).
Lazy plugin shortcuts appear before loading; filetype-specific mappings appear when their buffer is open.

## Mode `n`

| Key | Description | Scope |
| --- | --- | --- |
| <code>&lt;leader&gt; </code> | Smart Find Files | global |
| <code>&lt;leader&gt;-</code> | Open oil file explorer | global |
| <code>&lt;leader&gt;.</code> | Toggle Scratch Buffer | global |
| <code>&lt;leader&gt;/</code> | Toggle line comment | global |
| <code>&lt;leader&gt;:</code> | Command History | global |
| <code>&lt;leader&gt;S</code> | Select Scratch Buffer | global |
| <code>&lt;leader&gt;T</code> | Theme Picker | global |
| <code>&lt;leader&gt;bD</code> | Close other buffers in tab | global |
| <code>&lt;leader&gt;bd</code> | Close buffer | global |
| <code>&lt;leader&gt;cR</code> | Rename File | global |
| <code>&lt;leader&gt;cd</code> | Diagnostics (buffer) | global |
| <code>&lt;leader&gt;ch</code> | Config health | global |
| <code>&lt;leader&gt;cl</code> | LSP Definitions / references / ... (Trouble) | global |
| <code>&lt;leader&gt;cn</code> | Next diagnostic | global |
| <code>&lt;leader&gt;cp</code> | Previous diagnostic | global |
| <code>&lt;leader&gt;cs</code> | Symbols (Trouble) | global |
| <code>&lt;leader&gt;cw</code> | Open oil in nvim's working directory | global |
| <code>&lt;leader&gt;dl</code> | Line diagnostics | global |
| <code>&lt;leader&gt;e</code> | File Explorer | global |
| <code>&lt;leader&gt;fB</code> | All Buffers | global |
| <code>&lt;leader&gt;fF</code> | Find Files (cwd) | global |
| <code>&lt;leader&gt;fG</code> | Git Files | global |
| <code>&lt;leader&gt;fS</code> | Workspace Symbols | global |
| <code>&lt;leader&gt;fT</code> | Terminal (cwd) | global |
| <code>&lt;leader&gt;fb</code> | Buffers | global |
| <code>&lt;leader&gt;fc</code> | Open keymap cheatsheet | global |
| <code>&lt;leader&gt;fd</code> | Diagnostics | global |
| <code>&lt;leader&gt;ff</code> | Find Files | global |
| <code>&lt;leader&gt;fg</code> | Grep (project) | global |
| <code>&lt;leader&gt;fh</code> | Help Pages | global |
| <code>&lt;leader&gt;fk</code> | Keymaps | global |
| <code>&lt;leader&gt;fm</code> | Format buffer (Conform) | global |
| <code>&lt;leader&gt;fn</code> | Notifications | global |
| <code>&lt;leader&gt;fp</code> | Projects | global |
| <code>&lt;leader&gt;fr</code> | Recent Files | global |
| <code>&lt;leader&gt;fs</code> | Document Symbols | global |
| <code>&lt;leader&gt;ft</code> | Terminal (project) | global |
| <code>&lt;leader&gt;gL</code> | Git Log Line | global |
| <code>&lt;leader&gt;gb</code> | Git Browse (line/repo) | global |
| <code>&lt;leader&gt;gd</code> | Git Diff (Hunks) | global |
| <code>&lt;leader&gt;gf</code> | Git Log File | global |
| <code>&lt;leader&gt;gk</code> | Git Branches | global |
| <code>&lt;leader&gt;gl</code> | Git Log | global |
| <code>&lt;leader&gt;gs</code> | Git Status | global |
| <code>&lt;leader&gt;kR</code> | HTTP scratchpad | global |
| <code>&lt;leader&gt;ka</code> | HTTP run all | global |
| <code>&lt;leader&gt;kr</code> | HTTP request | global |
| <code>&lt;leader&gt;lH</code> | Clear Fidget History | global |
| <code>&lt;leader&gt;lc</code> | Clear Active Progress | global |
| <code>&lt;leader&gt;lg</code> | Lazygit | global |
| <code>&lt;leader&gt;lh</code> | Fidget History | global |
| <code>&lt;leader&gt;lp</code> | Toggle LSP Progress HUD | global |
| <code>&lt;leader&gt;mA</code> | Restart kernel & run all cells | global |
| <code>&lt;leader&gt;mI</code> | Interrupt kernel | global |
| <code>&lt;leader&gt;mL</code> | Load Molten state | global |
| <code>&lt;leader&gt;mR</code> | Restart kernel (clear outputs) | global |
| <code>&lt;leader&gt;md</code> | Delete current cell output | global |
| <code>&lt;leader&gt;mh</code> | Hide output window | global |
| <code>&lt;leader&gt;mi</code> | Molten Init (select kernel) | global |
| <code>&lt;leader&gt;ml</code> | Evaluate current line | global |
| <code>&lt;leader&gt;mm</code> | Run current %% cell | global |
| <code>&lt;leader&gt;mn</code> | Notebook mode | global |
| <code>&lt;leader&gt;mo</code> | Show/enter output window | global |
| <code>&lt;leader&gt;mp</code> | Toggle Markdown render | global |
| <code>&lt;leader&gt;mr</code> | Re-evaluate cell | global |
| <code>&lt;leader&gt;ms</code> | Save Molten state | global |
| <code>&lt;leader&gt;n</code> | Notification History | global |
| <code>&lt;leader&gt;nf</code> | Reveal File | global |
| <code>&lt;leader&gt;pa</code> | Run with args | global |
| <code>&lt;leader&gt;ph</code> | Run from history | global |
| <code>&lt;leader&gt;pi</code> | Python interactive | global |
| <code>&lt;leader&gt;pr</code> | Repeat last run | global |
| <code>&lt;leader&gt;pt</code> | Toggle Python terminal | global |
| <code>&lt;leader&gt;py</code> | Run Python file | global |
| <code>&lt;leader&gt;qE</code> | Quarto: Update preview | global |
| <code>&lt;leader&gt;qN</code> | Quarto: Previous Python code block | global |
| <code>&lt;leader&gt;qP</code> | Quarto: Preview no watch | global |
| <code>&lt;leader&gt;qQ</code> | Quit All | global |
| <code>&lt;leader&gt;qR</code> | Quarto: Run above | global |
| <code>&lt;leader&gt;q[</code> | Quarto: Previous code block | global |
| <code>&lt;leader&gt;q]</code> | Quarto: Next code block | global |
| <code>&lt;leader&gt;qa</code> | Quarto: Activate LSP | global |
| <code>&lt;leader&gt;qal</code> | Quarto: Run all | global |
| <code>&lt;leader&gt;qc</code> | Quarto: Cell picker | global |
| <code>&lt;leader&gt;qd</code> | Diagnostics to quickfix | global |
| <code>&lt;leader&gt;qe</code> | Quarto: Render | global |
| <code>&lt;leader&gt;qg</code> | Grep to quickfix | global |
| <code>&lt;leader&gt;ql</code> | Quarto: Run line | global |
| <code>&lt;leader&gt;qn</code> | Quarto: Next Python code block | global |
| <code>&lt;leader&gt;qp</code> | Quarto: Preview | global |
| <code>&lt;leader&gt;qq</code> | Quit | global |
| <code>&lt;leader&gt;qr</code> | Quarto: Run cell | global |
| <code>&lt;leader&gt;rF</code> | Search and replace scratch | global |
| <code>&lt;leader&gt;rw</code> | Replace word | global |
| <code>&lt;leader&gt;s"</code> | Registers | global |
| <code>&lt;leader&gt;s/</code> | Search History | global |
| <code>&lt;leader&gt;sB</code> | Grep Open Buffers | global |
| <code>&lt;leader&gt;sC</code> | Commands | global |
| <code>&lt;leader&gt;sD</code> | Buffer Diagnostics | global |
| <code>&lt;leader&gt;sF</code> | Frecency (global) | global |
| <code>&lt;leader&gt;sG</code> | Grep (cwd) | global |
| <code>&lt;leader&gt;sL</code> | Restore last workspace | global |
| <code>&lt;leader&gt;sR</code> | Resume Picker | global |
| <code>&lt;leader&gt;sS</code> | Select saved workspace | global |
| <code>&lt;leader&gt;sT</code> | Todo/Fix/Fixme Quickfix | global |
| <code>&lt;leader&gt;sX</code> | Disable session autosave | global |
| <code>&lt;leader&gt;sf</code> | Frecency (cwd) | global |
| <code>&lt;leader&gt;sg</code> | Grep (project) | global |
| <code>&lt;leader&gt;sj</code> | Jumps | global |
| <code>&lt;leader&gt;sl</code> | Location List | global |
| <code>&lt;leader&gt;sm</code> | Marks | global |
| <code>&lt;leader&gt;sp</code> | Plugin Spec Search | global |
| <code>&lt;leader&gt;sq</code> | Quickfix List | global |
| <code>&lt;leader&gt;sr</code> | Search and replace | global |
| <code>&lt;leader&gt;ss</code> | Restore workspace | global |
| <code>&lt;leader&gt;st</code> | Todo Quickfix | global |
| <code>&lt;leader&gt;su</code> | Undo History | global |
| <code>&lt;leader&gt;sw</code> | Word / Selection | global |
| <code>&lt;leader&gt;tT</code> | Neotest: Run all tests in file | global |
| <code>&lt;leader&gt;td</code> | Neotest: Debug test | global |
| <code>&lt;leader&gt;tn</code> | Neotest: Next test | global |
| <code>&lt;leader&gt;tp</code> | Neotest: Previous test | global |
| <code>&lt;leader&gt;tr</code> | Neotest: Run last test | global |
| <code>&lt;leader&gt;tt</code> | Neotest: Run test | global |
| <code>&lt;leader&gt;tv</code> | Neotest: Open test output | global |
| <code>&lt;leader&gt;tw</code> | Neotest: Toggle watch mode | global |
| <code>&lt;leader&gt;u/</code> | Clear Search Highlight | global |
| <code>&lt;leader&gt;uC</code> | Colorschemes | global |
| <code>&lt;leader&gt;uM</code> | Refresh Mini Map | global |
| <code>&lt;leader&gt;um</code> | Toggle Mini Map | global |
| <code>&lt;leader&gt;un</code> | Dismiss all notifications | global |
| <code>&lt;leader&gt;wW</code> | Save All | global |
| <code>&lt;leader&gt;ww</code> | Save | global |
| <code>&lt;leader&gt;xL</code> | Location List (Trouble) | global |
| <code>&lt;leader&gt;xQ</code> | Quickfix List (Trouble) | global |
| <code>&lt;leader&gt;xT</code> | Todo/Fix/Fixme (Trouble) | global |
| <code>&lt;leader&gt;xX</code> | Buffer Diagnostics (Trouble) | global |
| <code>&lt;leader&gt;xt</code> | Todo (Trouble) | global |
| <code>&lt;leader&gt;xx</code> | Diagnostics (Trouble) | global |
| <code>&amp;</code> | :help &-default | global |
| <code>,</code> | Buffers | global |
| <code>.</code> | Live grep | global |
| <code>;</code> | Smart find | global |
| <code>&lt;C-1&gt;</code> | Buffer 1 | global |
| <code>&lt;C-2&gt;</code> | Buffer 2 | global |
| <code>&lt;C-3&gt;</code> | Buffer 3 | global |
| <code>&lt;C-4&gt;</code> | Buffer 4 | global |
| <code>&lt;C-5&gt;</code> | Buffer 5 | global |
| <code>&lt;C-6&gt;</code> | Buffer 6 | global |
| <code>&lt;C-7&gt;</code> | Buffer 7 | global |
| <code>&lt;C-8&gt;</code> | Buffer 8 | global |
| <code>&lt;C-9&gt;</code> | Buffer 9 | global |
| <code>&lt;C-A&gt;</code> | Select all | global |
| <code>&lt;C-B&gt;</code> | Nabla popup | global |
| <code>&lt;C-E&gt;</code> | Toggle Explorer | global |
| <code>&lt;C-F&gt;</code> | Fuzzy find in current buffer | global |
| <code>&lt;C-G&gt;</code> | Lazygit | global |
| <code>&lt;C-L&gt;</code> | :help CTRL-L-default | global |
| <code>&lt;C-Q&gt;</code> | Quit (confirm if modified) | global |
| <code>&lt;C-S-F&gt;</code> | Find in files | global |
| <code>&lt;C-S&gt;</code> | Save file | global |
| <code>&lt;C-T&gt;</code> | Toggle terminal | global |
| <code>&lt;C-W&gt;&lt;C-D&gt;</code> | Show diagnostics under the cursor | global |
| <code>&lt;C-W&gt;d</code> | Show diagnostics under the cursor | global |
| <code>&lt;Down&gt;</code> | Down | global |
| <code>&lt;F5&gt;</code> | Run current cell (F5) | global |
| <code>&lt;F6&gt;</code> | Run all cells (F6) | global |
| <code>&lt;F7&gt;</code> | Next cell (F7) | global |
| <code>&lt;F8&gt;</code> | Previous cell (F8) | global |
| <code>&lt;F9&gt;</code> | Show code actions | global |
| <code>&lt;S-Tab&gt;</code> | Previous buffer | global |
| <code>&lt;Tab&gt;</code> | Next buffer | global |
| <code>&lt;Up&gt;</code> | Up | global |
| <code>S</code> | Flash Treesitter | global |
| <code>Y</code> | :help Y-default | global |
| <code>[ </code> | Add empty line above cursor | global |
| <code>[&lt;C-L&gt;</code> | :lpfile | global |
| <code>[&lt;C-Q&gt;</code> | :cpfile | global |
| <code>[&lt;C-T&gt;</code> | :ptprevious | global |
| <code>[A</code> | :rewind | global |
| <code>[B</code> | :brewind | global |
| <code>[D</code> | Jump to the first diagnostic in the current buffer | global |
| <code>[L</code> | :lrewind | global |
| <code>[Q</code> | :crewind | global |
| <code>[T</code> | :trewind | global |
| <code>[a</code> | :previous | global |
| <code>[b</code> | :bprevious | global |
| <code>[d</code> | Previous diagnostic | global |
| <code>[e</code> | Previous error | global |
| <code>[l</code> | Previous location | global |
| <code>[q</code> | Previous quickfix | global |
| <code>[t</code> | Previous todo comment | global |
| <code>\</code> | Open oil | global |
| <code>] </code> | Add empty line below cursor | global |
| <code>]&lt;C-L&gt;</code> | :lnfile | global |
| <code>]&lt;C-Q&gt;</code> | :cnfile | global |
| <code>]&lt;C-T&gt;</code> | :ptnext | global |
| <code>]A</code> | :last | global |
| <code>]B</code> | :blast | global |
| <code>]D</code> | Jump to the last diagnostic in the current buffer | global |
| <code>]L</code> | :llast | global |
| <code>]Q</code> | :clast | global |
| <code>]T</code> | :tlast | global |
| <code>]a</code> | :next | global |
| <code>]b</code> | :bnext | global |
| <code>]d</code> | Next diagnostic | global |
| <code>]e</code> | Next error | global |
| <code>]l</code> | Next location | global |
| <code>]q</code> | Next quickfix | global |
| <code>]t</code> | Next todo comment | global |
| <code>gO</code> | vim.lsp.buf.document_symbol() | global |
| <code>gc</code> | Toggle comment | global |
| <code>gcc</code> | Toggle comment line | global |
| <code>gra</code> | vim.lsp.buf.code_action() | global |
| <code>gri</code> | vim.lsp.buf.implementation() | global |
| <code>grn</code> | vim.lsp.buf.rename() | global |
| <code>grr</code> | vim.lsp.buf.references() | global |
| <code>grt</code> | vim.lsp.buf.type_definition() | global |
| <code>grx</code> | vim.lsp.codelens.run() | global |
| <code>gx</code> | Opens filepath or URI under cursor with the system handler (file explorer, web browser, …) | global |
| <code>j</code> | Down | global |
| <code>k</code> | Up | global |
| <code>s</code> | Flash Jump | global |

## Mode `i`

| Key | Description | Scope |
| --- | --- | --- |
| <code>&lt;C-A&gt;</code> | Select all | global |
| <code>&lt;C-Q&gt;</code> | Quit (confirm if modified) | global |
| <code>&lt;C-S-F&gt;</code> | Find in files | global |
| <code>&lt;C-S&gt;</code> | Save file | global |
| <code>&lt;C-T&gt;</code> | Toggle terminal | global |
| <code>&lt;C-U&gt;</code> | :help i_CTRL-U-default | global |
| <code>&lt;C-W&gt;</code> | :help i_CTRL-W-default | global |
| <code>&lt;Left&gt;</code> | Smart left – jump to previous line if at start | global |
| <code>&lt;Right&gt;</code> | Smart right – jump to next line if at end | global |
| <code>&lt;S-Tab&gt;</code> | vim.snippet.jump if active, otherwise <S-Tab> | global |
| <code>&lt;Tab&gt;</code> | vim.snippet.jump if active, otherwise <Tab> | global |

## Mode `x`

| Key | Description | Scope |
| --- | --- | --- |
| <code>&lt;leader&gt;/</code> | Toggle selection comment | global |
| <code>&lt;leader&gt;mc</code> | Evaluate visual selection | global |
| <code>&lt;leader&gt;qv</code> | Quarto: Run selection | global |
| <code>&lt;leader&gt;sR</code> | Search and replace selection | global |
| <code>&lt;leader&gt;sw</code> | Word / Selection | global |
| <code>#</code> | :help v_#-default | global |
| <code>*</code> | :help v_star-default | global |
| <code>&lt;C-A&gt;</code> | Select all | global |
| <code>&lt;C-Q&gt;</code> | Quit (confirm if modified) | global |
| <code>&lt;C-S-F&gt;</code> | Find in files | global |
| <code>&lt;C-S&gt;</code> | Save file | global |
| <code>&lt;C-Space&gt;</code> | Expand syntax selection | global |
| <code>&lt;Down&gt;</code> | Down | global |
| <code>&lt;Up&gt;</code> | Up | global |
| <code>@</code> | :help v_@-default | global |
| <code>R</code> | Treesitter Search | global |
| <code>S</code> | Flash Treesitter | global |
| <code>[N</code> | Select previous sibling node | global |
| <code>[n</code> | Select previous node | global |
| <code>]N</code> | Select next sibling node | global |
| <code>]n</code> | Select next node | global |
| <code>ac</code> | Around class | global |
| <code>af</code> | Around function | global |
| <code>an</code> | Select parent (outer) node | global |
| <code>gc</code> | Toggle comment | global |
| <code>gra</code> | vim.lsp.buf.code_action() | global |
| <code>gx</code> | Opens filepath or URI under cursor with the system handler (file explorer, web browser, …) | global |
| <code>ic</code> | Inside class | global |
| <code>if</code> | Inside function | global |
| <code>in</code> | Select child (inner) node | global |
| <code>j</code> | Down | global |
| <code>k</code> | Up | global |
| <code>s</code> | Flash Jump | global |

## Mode `s`

| Key | Description | Scope |
| --- | --- | --- |
| <code>&lt;leader&gt;mc</code> | Evaluate visual selection | global |
| <code>&lt;leader&gt;qv</code> | Quarto: Run selection | global |
| <code>&lt;leader&gt;sR</code> | Search and replace selection | global |
| <code>&lt;C-A&gt;</code> | Select all | global |
| <code>&lt;C-Q&gt;</code> | Quit (confirm if modified) | global |
| <code>&lt;C-S-F&gt;</code> | Find in files | global |
| <code>&lt;C-S&gt;</code> | Save file | global |

## Mode `o`

| Key | Description | Scope |
| --- | --- | --- |
| <code>R</code> | Treesitter Search | global |
| <code>S</code> | Flash Treesitter | global |
| <code>ac</code> | Around class | global |
| <code>af</code> | Around function | global |
| <code>an</code> | Select parent (outer) node | global |
| <code>gc</code> | Comment textobject | global |
| <code>ic</code> | Inside class | global |
| <code>if</code> | Inside function | global |
| <code>in</code> | Select child (inner) node | global |
| <code>r</code> | Remote Flash | global |
| <code>s</code> | Flash Jump | global |

## Mode `t`

| Key | Description | Scope |
| --- | --- | --- |
| <code>&lt;C-T&gt;</code> | Toggle terminal | global |

## Mode `c`

| Key | Description | Scope |
| --- | --- | --- |
| <code>&lt;C-S&gt;</code> | Toggle Flash (cmdline) | global |

