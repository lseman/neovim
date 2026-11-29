return {
    -- 0.12 reads top-level offset_encoding; capabilities.offsetEncoding is ignored
    offset_encoding = "utf-16",
    cmd = {
        "clangd",
        "--background-index",
        "--header-insertion=iwyu",
        "--function-arg-placeholders",
        "--fallback-style=llvm",
        "--all-scopes-completion",
        "--completion-style=detailed",
    },
}
