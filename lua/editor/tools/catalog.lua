-- Executables and Mason packages for configured servers and formatter adapters.
-- Project-local tools take precedence over PATH and Mason installations.
return {
    servers = {
        ty = { command = "ty", package = "ty", project = "python", ensure = true },
        ruff = { command = "ruff", package = "ruff", project = "python", ensure = true },
        lua_ls = { command = "lua-language-server", package = "lua-language-server", ensure = true },
        biome = { command = "biome", package = "biome", project = "node", ensure = true },
        copilot = {
            command = "copilot-language-server",
            package = "copilot-language-server",
            project = "node",
            ensure = true,
        },
        clangd = { command = "clangd", package = "clangd" },
        rust_analyzer = { command = "rust-analyzer", package = "rust-analyzer" },
        vhdl_ls = { command = "vhdl_ls", package = "rust_hdl" },
    },
    formatters = {
        stylua = { command = "stylua", package = "stylua" },
        ruff_fix = { command = "ruff", package = "ruff", project = "python" },
        ruff_format = { command = "ruff", package = "ruff", project = "python" },
        biome = {
            command = "biome",
            package = "biome",
            project = "node",
            root_markers = { "biome.json", "biome.jsonc" },
        },
        prettierd = { command = "prettierd", package = "prettierd", project = "node" },
        prettier = { command = "prettier", package = "prettier", project = "node" },
        ["clang-format"] = { command = "clang-format", package = "clang-format" },
        ["google-java-format"] = { command = "google-java-format", package = "google-java-format" },
        ["cmake-format"] = { command = "cmake-format", package = "cmakelang", project = "python" },
        goimports = { command = "goimports", package = "goimports" },
        rustfmt = { command = "rustfmt" }, -- Supplied by the Rust toolchain.
        gofmt = { command = "gofmt" }, -- Supplied by the Go toolchain, not Mason.
    },
}
