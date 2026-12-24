-- Retain Lualine's rendering, mouse clicks, and width handling with a local list.
local Buffers = require "lualine.components.buffers"
local M = Buffers:extend()

function M:init(options)
    options.component_name = "buffers"
    Buffers.init(self, options)
end

function M:buffers()
    local result = {}
    Buffers.bufpos2nr = require("editor.buffers.tabs").list()
    for index, buf in ipairs(Buffers.bufpos2nr) do
        result[index] = self:new_buffer(buf, index)
    end
    return result
end

return M
