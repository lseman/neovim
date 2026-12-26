return {
    "Civitasv/cmake-tools.nvim",
    ft = { "c", "cpp", "cmake" },
    opts = {
        cmake_build_directory = "build",
        cmake_generate_options = { "-DCMAKE_EXPORT_COMPILE_COMMANDS=1" },
        -- Use the adapter from features/debug.lua instead of the default codelldb.
        cmake_dap_configuration = { name = "cpp", type = "gdb", request = "launch" },
    },
}
