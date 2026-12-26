-- Run: nvim --headless -u NONE -i NONE -l tests/features/pytest-target.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(root)
vim.opt.rtp:append(vim.fn.stdpath "data" .. "/site")
if not pcall(vim.treesitter.language.add, "python") or not vim.treesitter.language.add "python" then
    print "SKIP: pytest targets need the Python Tree-sitter parser"
    return
end
local pytest = require "features.python.pytest"
local lines = {
    "import pytest", -- 1
    "",
    "def helper():", -- 3
    "    return 1",
    "",
    "@pytest.mark.slow", -- 6
    "def test_plain():",
    "    def test_nested():", -- 8
    "        return 1",
    "",
    "    assert test_nested()", -- 11
    "",
    "class TestGroup:", -- 13
    "    value = 1",
    "",
    "    def setup_method(self):", -- 16
    "        pass",
    "",
    "    async def test_method(self):", -- 19
    "        assert self.value",
    "",
    "class LegacyCase(Base):", -- 22
    "    def test_legacy(self):",
    "        pass",
}
vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
for line, expected in pairs({
    [1] = "",
    [4] = "",
    [6] = "test_plain",
    [9] = "test_plain",
    [10] = "test_plain",
    [11] = "test_plain",
    [14] = "TestGroup",
    [17] = "TestGroup",
    [20] = "TestGroup::test_method",
    [24] = "LegacyCase::test_legacy",
}) do
    local actual = table.concat(pytest.names(0, line - 1), "::")
    assert(actual == expected, ("line %d: expected %q, got %q"):format(line, expected, actual))
end
vim.api.nvim_buf_set_name(0, "/tmp/project/test_file.py")
vim.api.nvim_win_set_cursor(0, { 20, 0 })
assert(pytest.target(0) == "/tmp/project/test_file.py::TestGroup::test_method")
assert(pytest.target(0, "file") == "/tmp/project/test_file.py")
vim.api.nvim_buf_set_lines(0, 0, -1, false, {})
assert(#pytest.names(0, 0) == 0, "an empty buffer selects the file")
print "PASS: pytest node IDs for functions, decorators, classes, methods, and files"
