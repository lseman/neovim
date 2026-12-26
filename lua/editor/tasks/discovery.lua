-- Read recipes as text. Listing tasks must never run Make, Just, or project scripts.
local M = {}

function M.add(root, available)
    local function file(name)
        return vim.fs.joinpath(root, name)
    end
    local function add(name, command)
        available[name] = available[name] or command
    end
    local function exists(name)
        return vim.fn.filereadable(file(name)) == 1
    end
    local function recipes(names, tool, pattern)
        for _, name in ipairs(names) do
            local stat = vim.uv.fs_stat(file(name))
            if stat and stat.type == "file" then
                if stat.size > 1024 * 1024 then
                    return
                end
                local ok, lines = pcall(vim.fn.readfile, file(name))
                if not ok then
                    return
                end
                for _, line in ipairs(lines) do
                    local target = line:match(pattern)
                    if target and not line:match ":%s*=" then
                        add(tool .. ":" .. target, tool .. " " .. target)
                    end
                end
                return
            end
        end
    end
    recipes({ "GNUmakefile", "makefile", "Makefile" }, "make", "^([%w_][%w_.%-]*)%s*:")
    recipes({ "justfile", "Justfile", ".justfile" }, "just", "^@?([%a_][%w_%-]*)%s*:")
    if exists "CMakeLists.txt" then
        -- Same build directory and compile database as :CMakeGenerate.
        add("cmake:configure", "cmake -S . -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=1")
        add("cmake:build", "cmake --build build --parallel " .. vim.uv.available_parallelism())
        add("cmake:test", "ctest --test-dir build --output-on-failure")
    end
    if exists "Cargo.toml" then
        for _, task in ipairs({ "build", "check", "test", "clippy", "fmt" }) do
            add("cargo:" .. task, "cargo " .. task)
        end
    end
    if
        exists "ty.toml"
        or exists "pyproject.toml"
        or exists "setup.py"
        or exists "pytest.ini"
        or exists "setup.cfg"
    then
        local python = require("features.python.context").resolve(file "pyproject.toml").executable
        local prefix = vim.fn.shellescape(python) .. " -m "
        add("python:pytest", prefix .. "pytest")
        local ty = require("editor.tools").executable(require("editor.tools.catalog").servers.ty, file "pyproject.toml")
            or "ty"
        add("python:ty:check", {
            command = vim.fn.shellescape(ty) .. " check --output-format concise --python " .. vim.fn.shellescape(
                python
            ),
            errorformat = "%f:%l:%c: %m",
        })
        add("python:ruff:check", prefix .. "ruff check")
        add("python:ruff:format-check", prefix .. "ruff format --check")
    end
end

return M
