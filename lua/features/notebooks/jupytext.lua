local M = {}

function M.setup()
    -- The pinned plugin exposes shell-escaped filenames and option values here.
    -- Keep that contract while giving each conversion its own cwd/environment.
    require("jupytext.commands").run_jupytext_command = function(input_file, options)
        local context = require("features.python.context").resolve(0, "jupytext")
        local command = vim.fn.shellescape(context.executable) .. " " .. input_file
        for name, value in pairs(options) do
            command = command .. " " .. name .. (value ~= "" and ("=" .. value) or "")
        end
        local result = vim.system({ vim.o.shell, vim.o.shellcmdflag, command }, {
            cwd = context.root,
            env = context.env,
            text = true,
        }):wait()
        if result.code ~= 0 then
            error("Jupytext conversion failed: " .. (result.stderr or result.stdout or "unknown error"))
        end
    end
end

return M
