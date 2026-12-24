return function(source, tools_module)
    source = source or 0
    local catalog = require "editor.tools.catalog"
    local tools, by_command = {}, {}
    local function add(spec, role)
        local item = by_command[spec.command]
        if not item then
            item = vim.deepcopy(spec)
            item.roles = {}
            item.path, item.provider = tools_module.executable(item, source)
            by_command[item.command] = item
            tools[#tools + 1] = item
        end
        item.roles[#item.roles + 1] = role
        return item
    end
    for name, spec in pairs(catalog.servers) do
        add(spec, "LSP: " .. name).selected = true
    end
    for ft, chain in pairs(require("plugins.lsp.conform").opts.formatters_by_ft) do
        local candidates = {}
        for _, name in ipairs(chain) do
            local spec = catalog.formatters[name]
            if spec then
                local item = add(spec, ft .. ": " .. name)
                if tools_module.formatter_enabled(name, source) then
                    candidates[#candidates + 1] = item
                end
            end
        end
        if chain.stop_after_first then
            local selected = candidates[1]
            for _, candidate in ipairs(candidates) do
                if candidate.path then
                    selected = candidate
                    break
                end
            end
            if selected then
                selected.selected = true
            end
        else
            for _, candidate in ipairs(candidates) do
                candidate.selected = true
            end
        end
    end
    table.sort(tools, function(a, b)
        return a.command < b.command
    end)
    for _, item in ipairs(tools) do
        table.sort(item.roles)
        item.status = item.path and "available"
            or not item.selected and "fallback"
            or not item.package and "manual"
            or "missing"
    end
    return tools
end
