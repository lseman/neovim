vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.rtp:prepend(vim.fn.getcwd() .. "/local/notebook.nvim")
if
    not require("editor.tools").executable(
        require("config.tools").servers.basedpyright,
        vim.fn.getcwd() .. "/test.ipynb"
    )
then
    print "SKIP: BasedPyright is unavailable"
    return
end
local api = vim.api
local temp = vim.fn.tempname()
vim.fn.mkdir(temp, "p")
local path = temp .. "/test.ipynb"
local function cell(source)
    return { cell_type = "code", source = source, metadata = vim.empty_dict(), outputs = {} }
end
vim.fn.writefile(
    {
        vim.json.encode({
            nbformat = 4,
            metadata = vim.empty_dict(),
            cells = {
                cell "class Model:\n    def notebook_method(self) -> int:\n        return 1\nmodel = Model()",
                cell "result = model.notebook_method()\nbad: str = result",
            },
        }),
    },
    path
)
local nb = require "notebook"
nb.setup({ recovery = false, images = false, on_refresh = require("editor.notebook_lsp").refresh })
local lsp = require "editor.notebook_lsp"
lsp.setup()
local view = nb.open(path)
local buf = nb.edit_at(view, 2)
assert(
    vim.wait(10000, function()
        for _, client in ipairs(vim.lsp.get_clients({ name = "notebook-python" })) do
            if client.initialized then
                return true
            end
        end
    end),
    "server did not initialize"
)
assert(
    vim.wait(10000, function()
        for _, d in ipairs(vim.diagnostic.get(buf)) do
            if d.lnum == 1 and d.code == "reportAssignmentType" then
                return true
            end
        end
    end),
    "Expected a cross-cell assignment diagnostic"
)
api.nvim_win_set_cursor(0, { 1, 18 })
lsp.definition()
assert(
    vim.wait(5000, function()
        return vim.b.notebook_cell == 1
    end),
    "definition did not jump to cell 1"
)
assert(api.nvim_win_get_cursor(0)[1] == 2)
local first = api.nvim_get_current_buf()
api.nvim_buf_set_lines(first, 1, 2, false, { "    def unsaved_method(self) -> int:" })
nb.edit_at(view, 2)
api.nvim_buf_set_lines(buf, 0, -1, false, { "model." })
local response
require("editor.notebook_completion").new():get_completions({ bufnr = buf, cursor = { 1, 6 } }, function(result)
    response = result
end)
assert(vim.wait(5000, function()
    return response ~= nil
end))
assert(
    vim.iter(response.items):any(function(item)
        return item.label == "unsaved_method"
    end),
    vim.inspect(response)
)
api.nvim_buf_delete(view, { force = true })
vim.fn.delete(temp, "rf")
print "PASS: live BasedPyright cross-cell diagnostics, definition, and unsaved Blink completion"
