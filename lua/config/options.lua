-- Over SSH, reach the local clipboard through the terminal (OSC52). Otherwise
-- Neovim picks a system tool such as wl-copy, which needs no terminal permission.
if vim.env.SSH_TTY or vim.env.SSH_CONNECTION then
    local osc52 = require "vim.ui.clipboard.osc52"
    vim.g.clipboard = {
        name = "OSC52",
        copy = { ["+"] = osc52.copy "+", ["*"] = osc52.copy "*" },
        paste = { ["+"] = osc52.paste "+", ["*"] = osc52.paste "*" },
    }
end

-- ============================
-- Editor Option Groups
-- ============================

local ui_options = {
    number = true,
    relativenumber = false,
    showmatch = true,
    termguicolors = true,
    showbreak = "↳ ",
    breakindent = true,
    linebreak = true,
    wrap = false,
    mouse = "a",
    clipboard = "unnamedplus",
    signcolumn = "yes",
    scrolloff = 5,
    sidescrolloff = 8,
    splitkeep = "screen",
    confirm = true,
    smoothscroll = true, -- native smooth scrolling (0.10+)
    splitright = true,
    splitbelow = true,
    virtualedit = "block", -- free cursor in visual-block mode
    jumpoptions = "view", -- restore view on <C-o>/<C-i> (0.10+)
    exrc = true, -- allow project-local .nvim.lua config (0.10+)
    laststatus = 3,
    winborder = require("config.ui").border,
    fillchars = { eob = " " }, -- no ~ tildes at end of buffer
}

local search_options = {
    ignorecase = true,
    smartcase = true,
    hlsearch = true,
    incsearch = true,
}

local indent_options = {
    tabstop = 4,
    softtabstop = 4,
    shiftwidth = 4,
    expandtab = true,
    autoindent = true,
    smartindent = true,
    shiftround = true,
}

local completion_options = {
    wildmode = "longest,list,full",
    pumheight = 10,
    completeopt = "menu,menuone,noselect",
    inccommand = "split",
}

local file_options = {
    backup = false,
    swapfile = false,
    undofile = true,
    writebackup = false,
}

local performance_options = {
    hidden = true,
    history = 10000, -- command and search history entries
    synmaxcol = 240,
    updatetime = 200, -- faster completion/CursorHold trigger
    timeoutlen = 300,
}

-- ============================
-- Apply All Options
-- ============================

local function apply_options(opts)
    for key, value in pairs(opts) do
        vim.opt[key] = value
    end
end

for _, opts in ipairs({
    ui_options,
    search_options,
    indent_options,
    completion_options,
    file_options,
    performance_options,
}) do
    apply_options(opts)
end

local undodir = vim.fs.joinpath(vim.fn.stdpath "state", "undo")
vim.fn.mkdir(undodir, "p")
vim.opt.undodir = undodir

if vim.fn.executable "rg" == 1 then
    vim.opt.grepprg = "rg --vimgrep --smart-case --hidden --glob=!.git"
    vim.opt.grepformat = "%f:%l:%c:%m,%f:%l:%m"
end

vim.opt.diffopt:append "linematch:60"
vim.opt.shortmess:append "Ic"
vim.opt.sessionoptions:append "globals"

-- ============================
-- Native Folding (Treesitter + LSP)
-- ============================
vim.o.foldmethod = "expr"
vim.o.foldexpr = "v:lua.vim.treesitter.foldexpr()"
vim.o.foldlevel = 99
vim.o.foldlevelstart = 99
vim.o.foldcolumn = "1"
