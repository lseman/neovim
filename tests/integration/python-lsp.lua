-- Run with nvim --headless -u NONE -i NONE -l tests/integration/python-lsp.lua
vim.env.XDG_STATE_HOME = vim.fn.tempname()
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(vim.fn.stdpath "data" .. "/lazy/nvim-lspconfig")
vim.opt.rtp:append(root .. "/after")
require("config.compat").setup()
local tools = require "editor.tools"
local temp = vim.fn.tempname() .. " python"
vim.fn.mkdir(temp, "p")
temp = assert(vim.uv.fs_realpath(temp))
local file = temp .. "/example.py"
vim.fn.writefile({}, temp .. "/pyproject.toml")
local venv = temp .. "/venv"
local setup = vim.system({ "python3", "-m", "venv", "--without-pip", venv }):wait()
assert(setup.code == 0, setup.stderr)
local site = vim.fn.glob(venv .. "/lib/python*/site-packages")
assert(site ~= "")
vim.fn.writefile({ "answer: int" }, site .. "/test_ty_environment.pyi")
vim.fn.writefile(
    { "import os", "from test_ty_environment import answer", "print(undefined_name)", "bad: str = answer" },
    file
)
vim.cmd.edit(vim.fn.fnameescape(file))
vim.bo.filetype = "python"
local clients = {}
local ok, err = pcall(function()
    for _, name in ipairs({ "ty", "ruff" }) do
        local config = vim.deepcopy(vim.lsp.config[name])
        config.cmd = tools.lsp_command(name, config.cmd)
        config.root_dir = temp
        config.name = name
        clients[name] = vim.lsp.get_client_by_id(assert(vim.lsp.start(config)))
    end
    local counts = {}
    local ready = vim.wait(10000, function()
        counts = {}
        for _, d in ipairs(vim.diagnostic.get(0)) do
            local code = d.code or d.message
            counts[code] = (counts[code] or 0) + 1
        end
        return counts.F401 and counts["invalid-assignment"] and counts["unresolved-reference"]
    end)
    assert(
        ready and not counts["unresolved-import"] and not counts.F821 and counts["unresolved-reference"] == 1,
        vim.inspect(counts)
    )
    assert(clients.ty.server_capabilities.hoverProvider and not clients.ruff.server_capabilities.hoverProvider)
    local tasks = require "editor.tasks"
    assert(tasks.run_named("python:ty:check", { root = temp }))
    assert(vim.wait(10000, function()
        return not tasks.running()
    end))
    assert(
        vim.iter(vim.fn.getqflist()):any(function(item)
            return item.valid == 1 and item.lnum == 4 and item.text:find("invalid-assignment", 1, true)
        end),
        vim.inspect(vim.fn.getqflist())
    )
end)
for _, client in pairs(clients) do
    client:stop()
end
vim.fn.delete(temp, "rf")
assert(ok, err)
print "PASS: ty and Ruff report distinct Python diagnostics"
