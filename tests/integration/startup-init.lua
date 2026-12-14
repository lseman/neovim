-- Exercise real configuration and plugins without provisioning parsers/tools or
-- launching language servers. Those external programs have separate smoke tests.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.g.startup_test_errors = {}
local function record(message)
    local errors = vim.g.startup_test_errors
    errors[#errors + 1] = tostring(message)
    vim.g.startup_test_errors = errors
end
local wrapped = {}
local function watch_notifications()
    local notify = vim.notify
    if wrapped[notify] then
        return
    end
    local wrapper = function(message, level, ...)
        if level == vim.log.levels.ERROR then
            record(message)
        end
        return notify(message, level, ...)
    end
    wrapped[wrapper], vim.notify = true, wrapper
end
watch_notifications()
vim.api.nvim_create_autocmd("User", {
    pattern = { "LazyLoad", "VeryLazy" },
    callback = watch_notifications,
})
local runtime = require "config.runtime"
local runtime_setup = runtime.setup
runtime.setup = function(...)
    local ok = runtime_setup(...)
    if not ok then
        record "Editor runtime setup failed"
    end
    return ok
end
vim.lsp.enable = function() end
local lazy_path = vim.fs.joinpath(vim.fn.stdpath "data", "lazy", "lazy.nvim")
vim.opt.rtp:prepend(lazy_path)
local lazy = require "lazy"
local util = require "lazy.core.util"
local report_error = util.error
util.error = function(message, ...)
    record(message)
    return report_error(message, ...)
end
local setup = lazy.setup
lazy.setup = function(opts)
    -- Apply overrides after the real category imports, using Lazy's normal merge.
    for _, plugin in ipairs({ "nvim-treesitter/nvim-treesitter", "mason-org/mason-lspconfig.nvim" }) do
        opts.spec[#opts.spec + 1] = {
            plugin,
            opts = function(_, config)
                config.ensure_installed = {}
            end,
        }
    end
    -- mason-lspconfig refreshes the registry even with no tools to install.
    opts.spec[#opts.spec + 1] = { "mason-org/mason.nvim", opts = { registries = {}, system_registries = {} } }
    opts.install.missing = false
    opts.checker.enabled = false
    opts.change_detection.enabled = false
    -- No builds or network updates are part of a startup smoke test.
    opts.lockfile = vim.fs.joinpath(vim.fn.stdpath "state", "startup-lock.json")
    vim.fn.mkdir(vim.fs.dirname(opts.lockfile), "p")
    vim.fn.writefile(vim.fn.readfile(root .. "/lazy-lock.json"), opts.lockfile)
    return setup(opts)
end
local ok, err = pcall(dofile, root .. "/init.lua")
watch_notifications()
if not ok then
    vim.api.nvim_err_writeln(tostring(err))
    vim.cmd.cquit()
end
