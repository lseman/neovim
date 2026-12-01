-- Explicit placements for notebook MIME outputs; no image-query discovery needed.
local M = {}
local buffers = {}

local function snacks()
    return rawget(_G, "Snacks") and Snacks.image or nil
end

local function live_marks(buf, placement, ns)
    for _, id in ipairs(placement.eids) do
        local mark = vim.api.nvim_buf_get_extmark_by_id(buf, ns, id, { details = true })
        if #mark > 0 and not mark[3].invalid then
            return true
        end
    end
    return false
end

function M.clear(buf)
    local state = buffers[buf]
    buffers[buf] = nil
    if state then
        for _, placement in pairs(state.placements) do
            placement:close()
        end
    end
end

local function place(buf)
    local state, image = buffers[buf], snacks()
    if not state or not image or not state.ready or not vim.api.nvim_buf_is_valid(buf) then
        return
    end
    local env = image.terminal.env()
    if not image.supports_terminal() then
        state.mode = "terminal does not support Kitty graphics"
        return
    end
    if not env.placeholders then
        state.mode = "floating preview (cursor on image, or :NotebookImage)"
        if not state.floating then
            state.floating = true
            vim.b[buf].snacks_image_attached = nil
            image.doc.attach(buf)
        end
        return
    end
    state.mode = "inline"
    local remaining = vim.tbl_extend("force", {}, state.placements)
    local counts = {}
    for _, original in ipairs(state.entries) do
        local entry = original
        if entry.math then
            local ok, src = pcall(require("notebook.math").source, buf, entry.math)
            entry = ok and src and vim.tbl_extend("force", {}, entry, { src = src }) or nil
        end
        if entry then
            counts[entry.src] = (counts[entry.src] or 0) + 1
            local key = entry.src .. ":" .. counts[entry.src]
            local placement = state.placements[key]
            if placement and not placement.closed and not live_marks(buf, placement, image.placement.ns) then
                placement:close()
            end
            if not placement or placement.closed then
                placement = image.placement.new(buf, entry.src, {
                    pos = { entry.row, entry.col or 0 },
                    range = { entry.row, entry.col or 0, entry.end_row or entry.row, entry.finish },
                    type = entry.math and "math" or "image",
                    inline = true,
                    conceal = true,
                    auto_resize = true,
                    max_width = state.options.image_max_width or 80,
                    max_height = state.options.image_max_height or 30,
                })
                state.placements[key] = placement
            elseif
                placement.opts.pos[1] ~= entry.row
                or placement.opts.pos[2] ~= (entry.col or 0)
                or not vim.deep_equal(
                    placement.opts.range,
                    { entry.row, entry.col or 0, entry.end_row or entry.row, entry.finish }
                )
            then
                placement.opts.pos = { entry.row, entry.col or 0 }
                placement.opts.range = { entry.row, entry.col or 0, entry.end_row or entry.row, entry.finish }
                placement:show()
                placement:update()
            end
            remaining[key] = nil
        end
    end
    for key, placement in pairs(remaining) do
        placement:close()
        state.placements[key] = nil
    end
end

function M.prepare(buf, options)
    M.clear(buf)
    local image = snacks()
    if not image then
        return
    end
    -- The notebook owns these placements; prevent duplicate auto-document images.
    vim.b[buf].snacks_image_attached = true
    buffers[buf] = { entries = {}, placements = {}, options = options or {}, mode = "no images", ready = false }
    local group = vim.api.nvim_create_augroup("NotebookImages" .. buf, { clear = true })
    vim.api.nvim_create_autocmd("BufWinEnter", {
        group = group,
        buffer = buf,
        callback = function()
            place(buf)
        end,
    })
    vim.api.nvim_create_autocmd("ColorScheme", {
        group = group,
        callback = function()
            place(buf)
        end,
    })
    vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
        group = group,
        buffer = buf,
        once = true,
        callback = function()
            M.clear(buf)
            pcall(vim.api.nvim_del_augroup_by_id, group)
        end,
    })
end

function M.update(buf, entries)
    local state = buffers[buf]
    if not state then
        return
    end
    -- Incremental updates preserve image marks; place() only recreates invalid
    -- placements or replaces images whose source changed.
    local math_enabled = state.options.math ~= false and require("notebook.math").available()
    state.entries = vim.tbl_filter(function(entry)
        return not entry.math or math_enabled
    end, entries)
    if state.options.images == false then
        state.mode = "disabled"
        return
    end
    if state.ready then
        return place(buf)
    end
    if #state.entries == 0 or state.detecting then
        return
    end
    state.detecting, state.mode = true, "detecting terminal"
    snacks().terminal.detect(function()
        if buffers[buf] == state then
            state.ready = true
            place(buf)
        end
    end)
end

function M.has(buf)
    return buffers[buf] and #buffers[buf].entries > 0 or false
end

function M.info(buf)
    local state = buffers[buf]
    return state and (state.mode .. " · " .. #state.entries .. " image(s)") or "Snacks image renderer unavailable"
end

function M.open(buf, row)
    local state = assert(buffers[buf], "Snacks image renderer is not available")
    local chosen
    for _, entry in ipairs(state.entries) do
        if not chosen or math.abs(entry.row - row) < math.abs(chosen.row - row) then
            chosen = entry
        end
    end
    assert(chosen, "This notebook has no image outputs")
    assert(snacks().supports_terminal(), "Terminal cannot display images; check :checkhealth snacks")
    local src = chosen.src or require("notebook.math").source(buf, chosen.math)
    if chosen.math then
        local converted = snacks().image.new(src)
        assert(converted:ready(), "Equation is still converting; try again once it appears")
        src = converted.file
    end
    Snacks.win({ file = src, width = 0.8, height = 0.7 })
end

return M
