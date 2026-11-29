vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/molten-nvim")
vim.g.python3_host_prog = vim.env.MOLTEN_PYTHON or vim.fn.exepath "python3"
vim.g.molten_image_provider = "none"
vim.g.molten_auto_open_output = false
vim.g.molten_save_path = vim.env.MOLTEN_SMOKE_DIR
require("editor.statusline").setup()
