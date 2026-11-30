-- Snacks shortcuts. "Project" actions follow editor.root; "cwd" ones follow :pwd.
local function root()
    return require("editor.root").get()
end

local function picker(name)
    return function()
        Snacks.picker[name]()
    end
end

-- Run a picker in the directory returned by `cwd`, resolved when the key is pressed.
local function picker_in(name, cwd)
    return function()
        Snacks.picker[name]({ cwd = cwd() })
    end
end

local function terminal_in(cwd)
    return function()
        Snacks.terminal.toggle(nil, { cwd = cwd() })
    end
end

local function cwd()
    return vim.fn.getcwd()
end

local function lazygit()
    local repository = Snacks.git.get_root()
    if repository then
        Snacks.lazygit({ cwd = repository })
    else
        vim.notify("Not a git repository", vim.log.levels.WARN)
    end
end

return {
    -- Scratch buffers and notifications
    {
        "<leader>.",
        function()
            Snacks.scratch()
        end,
        desc = "Toggle Scratch Buffer",
    },
    {
        "<leader>S",
        function()
            Snacks.scratch.select()
        end,
        desc = "Select Scratch Buffer",
    },
    {
        "<leader>n",
        function()
            Snacks.notifier.show_history()
        end,
        desc = "Notification History",
    },
    {
        "<leader>un",
        function()
            Snacks.notifier.hide()
        end,
        desc = "Dismiss all notifications",
    },

    -- Files, buffers, and terminals
    { "<leader><space>", picker_in("smart", root), desc = "Smart Find Files" },
    { "<leader>ff", picker_in("files", root), desc = "Find Files" },
    { "<leader>fF", picker_in("files", cwd), desc = "Find Files (cwd)" },
    {
        "<leader>fC",
        picker_in("files", function()
            return vim.fn.stdpath "config"
        end),
        desc = "Config Files",
    },
    { "<leader>fG", picker_in("git_files", root), desc = "Git Files" },
    { "<leader>fp", picker "projects", desc = "Projects" },
    { "<leader>fr", picker "recent", desc = "Recent Files" },
    { "<leader>fb", picker "buffers", desc = "Buffers" },
    {
        "<leader>fB",
        function()
            Snacks.picker.buffers({
                title = "All buffers",
                filter = {
                    filter = function()
                        return true
                    end,
                },
                actions = { bufdelete = require("snacks.picker.actions").bufdelete },
            })
        end,
        desc = "All Buffers",
    },
    {
        "<leader>e",
        function()
            Snacks.explorer({ cwd = root() })
        end,
        desc = "File Explorer",
    },
    {
        "<leader>nf",
        function()
            Snacks.explorer.reveal()
        end,
        desc = "Reveal File",
    },
    {
        "<leader>cR",
        function()
            Snacks.rename.rename_file()
        end,
        desc = "Rename File",
    },
    { "<leader>ft", terminal_in(root), desc = "Terminal (project)" },
    { "<leader>fT", terminal_in(cwd), desc = "Terminal (cwd)" },

    -- Search
    { "<leader>sg", picker_in("grep", root), desc = "Grep (project)" },
    { "<leader>sG", picker_in("grep", cwd), desc = "Grep (cwd)" },
    { "<leader>sB", picker "grep_buffers", desc = "Grep Open Buffers" },
    { "<leader>sw", picker_in("grep_word", root), mode = { "n", "x" }, desc = "Word / Selection" },
    {
        "<leader>sf",
        function()
            Snacks.picker.smart({ filter = { cwd = true } })
        end,
        desc = "Frecency (cwd)",
    },
    { "<leader>sF", picker "smart", desc = "Frecency (global)" },
    { "<leader>:", picker "command_history", desc = "Command History" },
    { '<leader>s"', picker "registers", desc = "Registers" },
    { "<leader>s/", picker "search_history", desc = "Search History" },
    { "<leader>sC", picker "commands", desc = "Commands" },
    { "<leader>sD", picker "diagnostics_buffer", desc = "Buffer Diagnostics" },
    { "<leader>sj", picker "jumps", desc = "Jumps" },
    { "<leader>sl", picker "loclist", desc = "Location List" },
    { "<leader>sm", picker "marks", desc = "Marks" },
    { "<leader>sp", picker "lazy", desc = "Plugin Spec Search" },
    { "<leader>sq", picker "qflist", desc = "Quickfix List" },
    { "<leader>sR", picker "resume", desc = "Resume Picker" },
    { "<leader>su", picker "undo", desc = "Undo History" },
    { "<leader>fd", picker "diagnostics", desc = "Diagnostics" },
    { "<leader>fh", picker "help", desc = "Help Pages" },
    { "<leader>fk", picker "keymaps", desc = "Keymaps" },
    { "<leader>fn", picker "notifications", desc = "Notifications" },
    { "<leader>fs", picker "lsp_symbols", desc = "Document Symbols" },
    { "<leader>fS", picker "lsp_workspace_symbols", desc = "Workspace Symbols" },

    -- Git
    { "<leader>gk", picker "git_branches", desc = "Git Branches" },
    { "<leader>gl", picker "git_log", desc = "Git Log" },
    { "<leader>gL", picker "git_log_line", desc = "Git Log Line" },
    { "<leader>gf", picker "git_log_file", desc = "Git Log File" },
    { "<leader>gd", picker "git_diff", desc = "Git Diff (Hunks)" },
    { "<leader>gs", picker "git_status", desc = "Git Status" },
    {
        "<leader>gb",
        function()
            Snacks.gitbrowse()
        end,
        desc = "Git Browse (line/repo)",
    },
    { "<C-g>", lazygit, desc = "Lazygit" },
    { "<leader>lg", lazygit, desc = "Lazygit" },
}
