-- CI provisioning only: use an isolated XDG_DATA_HOME, never update existing plugins.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
local lock = vim.json.decode(table.concat(vim.fn.readfile(root .. "/lazy-lock.json"), "\n"))
local directory = vim.fs.joinpath(vim.fn.stdpath "data", "lazy")
local function command(args)
    local result = vim.system(args, { text = true, timeout = 60000 }):wait()
    assert(result.code == 0, table.concat(args, " ") .. "\n" .. (result.stderr or ""))
    return vim.trim(result.stdout or "")
end
local function install(name, url)
    local revision = assert(lock[name], "Missing plugin lock: " .. name).commit
    local path = vim.fs.joinpath(directory, name)
    if vim.fn.isdirectory(path) == 1 then
        assert(
            command({ "git", "-C", path, "rev-parse", "HEAD" }) == revision,
            "Use a fresh XDG_DATA_HOME; refusing to update " .. name
        )
        return
    end
    command({ "git", "init", "-q", path })
    command({ "git", "-C", path, "remote", "add", "origin", url })
    command({ "git", "-C", path, "fetch", "-q", "--depth=1", "origin", revision })
    command({ "git", "-C", path, "checkout", "-q", "--detach", "FETCH_HEAD" })
    print("Installed locked " .. name)
end
install("lazy.nvim", "https://github.com/folke/lazy.nvim.git")
vim.opt.rtp:prepend(vim.fs.joinpath(directory, "lazy.nvim"))
local config = require "lazy.core.config"
config.options = vim.deepcopy(config.defaults)
local specs
package.loaded.lazy = {
    setup = function(opts)
        specs = opts.spec
    end,
}
dofile(root .. "/lua/config/lazy.lua")
local parsed = require("lazy.core.plugin").Spec.new(specs, { pkg = false })
for _, notification in ipairs(parsed.notifs) do
    assert(notification.level < vim.log.levels.ERROR, notification.msg)
end
for _, name in ipairs(vim.tbl_keys(parsed.plugins)) do
    local plugin = parsed.plugins[name]
    if plugin.url then
        install(name, plugin.url)
    end
end
print "PASS: complete plugin graph installed at locked revisions"
