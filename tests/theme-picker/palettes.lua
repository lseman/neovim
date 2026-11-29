local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local temp = vim.fn.tempname()
vim.fn.mkdir(temp .. "/themes/colors", "p")
vim.fn.mkdir(temp .. "/themes/lua/config", "p")
vim.env.XDG_CACHE_HOME = temp .. "/cache"
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(root .. "/local/theme-picker")
vim.opt.rtp:prepend(temp .. "/themes")
local ui_source = temp .. "/themes/lua/config/ui.lua"
vim.fn.writefile({ "return dofile(" .. vim.inspect(root .. "/lua/config/ui.lua") .. ")" }, ui_source)
vim.fn.writefile({ "{}" }, temp .. "/themes/lazy-lock.json")
local function theme(name, bg)
    vim.fn.writefile({
        "vim.g.palette_probe = (vim.g.palette_probe or 0) + 1",
        "vim.g.colors_name = " .. vim.inspect(name),
        'vim.api.nvim_set_hl(0, "Normal", { fg = "#abcdef", bg = ' .. vim.inspect(bg) .. " })",
        'vim.api.nvim_set_hl(0, "Function", { fg = "#123456" })',
    }, temp .. "/themes/colors/" .. name .. ".lua")
end
theme("cache-a", "#112233")
theme("cache-b", "#445566")
vim.cmd.colorscheme "slate"
vim.o.background = "dark"
local original_theme, background = vim.g.colors_name, vim.o.background
local events = 0
vim.api.nvim_create_autocmd("ColorScheme", {
    callback = function()
        events = events + 1
    end,
})
local names = { "cache-a", "cache-b" }
local completion = vim.fn.getcompletion
vim.fn.getcompletion = function()
    return names
end
local palettes = require "theme_picker.palette"
local picker = require "theme_picker"
picker.open()
assert(#vim.api.nvim_list_wins() == 3 and palettes.is_pending(), "cold picker appears before swatches finish sampling")
assert(events == 0 and not vim.g.palette_probe, "opening the picker must not apply themes in the editor")
assert(
    vim.wait(5000, function()
        return not palettes.is_pending()
    end),
    "palette sampler timed out"
)
assert(palettes.get("cache-a").bg == "#112233" and palettes.get("cache-b").bg == "#445566")
assert(events == 0 and vim.g.colors_name == original_theme and vim.o.background == background)
local ns = vim.api.nvim_get_namespaces().ThemePickerHl
local painted = vim.api.nvim_get_hl(ns, { name = "TP_bg_cache_a" })
assert(painted.bg == tonumber("112233", 16), "background result updates the visible picker")
picker.close()

local request = temp .. "/request.json"
vim.fn.writefile({
    vim.json.encode({
        paths = vim.api.nvim_list_runtime_paths(),
        names = names,
        background = background,
        expected = "#112233",
    }),
}, request)
local fresh = vim.system({
    vim.v.progpath,
    "--headless",
    "-u",
    "NONE",
    "-i",
    "NONE",
    "-l",
    root .. "/tests/integration/theme-cache.lua",
    request,
}, { text = true }):wait()
assert(fresh.code == 0, fresh.stderr)

local function wait_for_cache()
    assert(vim.wait(5000, function()
        return not palettes.is_pending()
    end))
end
palettes.prepare(names, { temp .. "/unused-a", temp .. "/unused-b" }, function() end)
wait_for_cache()
palettes.prepare(names, { temp .. "/unused-b", temp .. "/unused-a" }, function() end)
assert(not palettes.is_pending(), "Lazy's unordered plugin paths must not invalidate cached palettes")
palettes.prepare(names, {}, function() end)
wait_for_cache()
theme("cache-a", "#223344")
palettes.prepare(names, {}, function() end)
assert(palettes.is_pending(), "editing a colorscheme invalidates swatches")
wait_for_cache()
assert(palettes.get("cache-a").bg == "#223344")
theme("cache-a", "#334455")
palettes.prepare(names, {}, function() end)
theme("cache-a", "#556677")
palettes.prepare(names, {}, function() end)
wait_for_cache()
assert(palettes.get("cache-a").bg == "#556677", "superseded workers cannot overwrite a newer cache")
vim.fn.writefile({ '{"test": "changed"}' }, temp .. "/themes/lazy-lock.json")
palettes.prepare(names, {}, function() end)
assert(palettes.is_pending(), "plugin lock changes invalidate swatches")
wait_for_cache()
vim.fn.writefile(
    { "-- changed styling", "return dofile(" .. vim.inspect(root .. "/lua/config/ui.lua") .. ")" },
    ui_source
)
palettes.prepare(names, {}, function() end)
assert(palettes.is_pending(), "UI configuration changes invalidate swatches")
wait_for_cache()
vim.o.background = "light"
palettes.prepare(names, {}, function() end)
assert(palettes.is_pending(), "background preferences have separate cache entries")
wait_for_cache()

vim.fn.writefile({ "{broken JSON" }, vim.fn.stdpath "cache" .. "/theme-picker/palettes-light.json")
package.loaded["theme_picker.palette"] = nil
palettes = require "theme_picker.palette"
palettes.prepare(names, {}, function() end)
assert(palettes.is_pending(), "corrupt caches are rebuilt")
wait_for_cache()

palettes.invalidate()
package.loaded["theme_picker.picker"] = nil
picker.open()
picker.close()
wait_for_cache()
assert(#vim.api.nvim_list_wins() == 1, "late palette results cannot reopen a closed picker")
local system = vim.system
palettes.invalidate()
vim.system = function()
    error "sampler unavailable"
end
palettes.prepare(names, {}, function() end)
assert(
    not palettes.is_pending() and palettes.get("cache-a").bg:match "^#",
    "launch failure leaves usable fallback swatches"
)
vim.system = system
vim.fn.getcompletion = completion
vim.fn.delete(temp, "rf")
print "PASS: immediate cold picker, isolated swatches, fresh-process cache, source/lock/UI/background invalidation, corrupt cache, close races, launch failure"
