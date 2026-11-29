local ensure_installed = {
    "c",
    "cpp",
    "rust",
    "lua",
    "vimdoc",
    "query",
    "markdown",
    "markdown_inline",
    "latex",
    "javascript",
    "typescript",
    "tsx",
    "html",
    "css",
    "bash",
    "regex",
    "json",
    "yaml",
    "toml",
    "cmake",
    "make",
    "dockerfile",
    "git_config",
    "git_rebase",
    "gitcommit",
    "gitignore",
    "python",
}

local excluded_filetypes = {
    snacks_picker_list = true,
    lazy = true,
    mason = true,
    alpha = true,
    dashboard = true,
    bigfile = true,
}

return {
    "nvim-treesitter/nvim-treesitter",
    lazy = false,
    opts = { ensure_installed = ensure_installed },
    init = function()
        vim.api.nvim_create_user_command("TSInstallAll", function()
            local spec = require("lazy.core.config").plugins["nvim-treesitter"]
            local opts = type(spec.opts) == "table" and spec.opts or {}
            local langs = opts.ensure_installed or {}
            if #langs == 0 then
                vim.notify("No Treesitter parsers in ensure_installed", vim.log.levels.WARN)
                return
            end
            require("nvim-treesitter").install(langs)
        end, { desc = "Install all Treesitter parsers" })
    end,
    build = ":TSUpdate",
    dependencies = {
        {
            "JoosepAlviste/nvim-ts-context-commentstring",
            opts = {
                enable_autocmd = false,
                languages = {
                    javascript = {
                        __default = "// %s",
                        jsx_element = "{/* %s */}",
                        jsx_fragment = "{/* %s */}",
                        jsx_attribute = "// %s",
                        comment = "// %s",
                    },
                    typescript = { __default = "// %s" },
                    tsx = {
                        __default = "// %s",
                        jsx_element = "{/* %s */}",
                        jsx_fragment = "{/* %s */}",
                        jsx_attribute = "// %s",
                    },
                },
            },
        },
        {
            "windwp/nvim-ts-autotag",
            opts = {},
        },
        {
            -- `main` nvim-treesitter dropped the old built-in textobjects
            -- module; this is the standalone companion rewritten for it.
            "nvim-treesitter/nvim-treesitter-textobjects",
            branch = "main",
            config = function()
                require("nvim-treesitter-textobjects").setup({
                    select = {
                        lookahead = true,
                        selection_modes = {
                            ["@function.outer"] = "V",
                            ["@class.outer"] = "V",
                        },
                    },
                })

                local select = require "nvim-treesitter-textobjects.select"
                local function textobj(query)
                    return function()
                        select.select_textobject(query, "textobjects")
                    end
                end

                vim.keymap.set({ "x", "o" }, "af", textobj "@function.outer", { desc = "Around function" })
                vim.keymap.set({ "x", "o" }, "if", textobj "@function.inner", { desc = "Inside function" })
                vim.keymap.set({ "x", "o" }, "ac", textobj "@class.outer", { desc = "Around class" })
                vim.keymap.set({ "x", "o" }, "ic", textobj "@class.inner", { desc = "Inside class" })
            end,
        },
    },

    config = function(_, opts)
        local treesitter = require "nvim-treesitter"

        -- `main` is a full rewrite: setup now only configures the install path.
        -- Parsers and queries live together under stdpath("data")/site.
        treesitter.setup()
        treesitter.install(opts.ensure_installed)

        local group = vim.api.nvim_create_augroup("TreesitterFeatures", { clear = true })
        vim.api.nvim_create_autocmd("FileType", {
            group = group,
            callback = function(args)
                if excluded_filetypes[vim.bo[args.buf].filetype] then
                    return
                end

                -- Measure the buffer's own content, not the file on disk: a
                -- jupytext-converted notebook keeps its buffer name pointing
                -- at the original .ipynb (often multi-MB with embedded
                -- output images) while the displayed qmd/markdown content is
                -- tiny. Stat-ing the file name skipped treesitter entirely
                -- for any such notebook, which looked like broken/missing
                -- syntax highlighting with no relation to the actual size
                -- of what's on screen.
                if require("editor.buffer").is_large(args.buf, require("editor.buffer").treesitter_bytes) then
                    return
                end

                -- Not every filetype has a parser. Missing parsers should fall back
                -- to normal syntax highlighting without producing an error.
                if pcall(vim.treesitter.start, args.buf) then
                    vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
                end
            end,
            desc = "Enable Tree-sitter highlighting and indentation",
        })

        -- Markdown/Quarto: a fenced code block added after an existing one
        -- (e.g. a ```{python} cell appended below a ```{bash} cell) can end
        -- up correctly parsed — the injected language tree and its query
        -- captures are right — but never actually painted, because the
        -- highlighter only populates extmarks for rows a window redraw has
        -- touched, and a newly created injection wasn't part of any redraw
        -- yet. Force a full reparse + redraw shortly after edits so new
        -- fences light up immediately instead of waiting for a scroll.
        local reparse_timers = {}
        vim.api.nvim_create_autocmd("FileType", {
            group = group,
            pattern = { "markdown", "quarto" },
            callback = function(args)
                local bufnr = args.buf
                if vim.b[bufnr].ts_reparse_attached then
                    return
                end
                vim.b[bufnr].ts_reparse_attached = true

                vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "InsertLeave" }, {
                    group = group,
                    buffer = bufnr,
                    callback = function()
                        local timer = reparse_timers[bufnr]
                        if timer then
                            timer:stop()
                            timer:close()
                        end
                        timer = vim.uv.new_timer()
                        reparse_timers[bufnr] = timer
                        timer:start(
                            150,
                            0,
                            vim.schedule_wrap(function()
                                -- A newer edit or buffer deletion can invalidate a queued callback.
                                if reparse_timers[bufnr] ~= timer then
                                    return
                                end
                                timer:close()
                                reparse_timers[bufnr] = nil
                                if not vim.api.nvim_buf_is_loaded(bufnr) then
                                    return
                                end
                                if
                                    require("editor.buffer").is_large(bufnr, require("editor.buffer").treesitter_bytes)
                                then
                                    return
                                end
                                local ok, parser = pcall(vim.treesitter.get_parser, bufnr)
                                if ok and parser then
                                    parser:parse(true)
                                    vim.cmd "redraw"
                                end
                            end)
                        )
                    end,
                })

                vim.api.nvim_create_autocmd("BufDelete", {
                    group = group,
                    buffer = bufnr,
                    once = true,
                    callback = function()
                        local timer = reparse_timers[bufnr]
                        if timer then
                            timer:stop()
                            timer:close()
                            reparse_timers[bufnr] = nil
                        end
                    end,
                })
            end,
            desc = "Force full reparse+redraw so new markdown/quarto code-fence injections highlight immediately",
        })

        -- Native Neovim 0.12 selection owns node traversal and shrinking.
        vim.keymap.set("x", "<C-Space>", function()
            vim.treesitter.select("parent", vim.v.count1)
        end, { desc = "Expand syntax selection", nowait = true })
    end,
}
