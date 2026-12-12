-- Analyze Python cells as one document in notebook order.
local M = {}
local api = vim.api
local uri_api = require("config.compat").uri
local sessions = {}
local ns = api.nvim_create_namespace "notebook.python"
local empty = { items = {}, is_incomplete_forward = false, is_incomplete_backward = false }

local function sync(session)
    local lines, spans = {}, {}
    for index, cell in ipairs(session.state.doc.data.cells) do
        if cell.cell_type == "code" then
            local editor = session.state.edits[index]
            local source = editor and api.nvim_buf_is_loaded(editor) and api.nvim_buf_get_lines(editor, 0, -1, false)
                or vim.split(require("notebook.document").text(cell.source), "\n", { plain = true })
            spans[index] = { first = #lines, last = #lines + #source }
            vim.list_extend(lines, source)
            vim.list_extend(lines, { "", "" })
        end
    end
    if #lines == 0 then
        lines = { "" }
    end
    session.spans = spans
    if not vim.deep_equal(lines, api.nvim_buf_get_lines(session.buf, 0, -1, false)) then
        session.diagnostics = nil
        api.nvim_buf_set_lines(session.buf, 0, -1, false, lines)
        for editor in pairs(session.state.editor_cells) do
            vim.diagnostic.reset(ns, editor)
        end
    end
end

local function diagnostics(session, items)
    for editor, cell in pairs(session.state.editor_cells) do
        local index = require("notebook.cells").index(session.state.doc, cell)
        local span = session.spans[index]
        if api.nvim_buf_is_loaded(editor) and not span then
            vim.diagnostic.reset(ns, editor)
        end
        if span and api.nvim_buf_is_loaded(editor) then
            local local_items = {}
            for _, item in ipairs(items) do
                if item.lnum >= span.first and item.lnum < span.last then
                    local copy = vim.deepcopy(item)
                    copy.lnum = copy.lnum - span.first
                    copy.end_lnum = math.min(item.end_lnum or item.lnum, span.last - 1) - span.first
                    local_items[#local_items + 1] = copy
                end
            end
            vim.diagnostic.set(ns, editor, local_items)
        end
    end
end

local function session_for(buf)
    local state = require("notebook").state(buf)
    if not state or not state.editor_cells[buf] or vim.bo[buf].filetype ~= "python" then
        return
    end
    local session = sessions[state.buf]
    if session then
        return session
    end
    local tool = require("config.tools").servers.basedpyright
    local executable = require("editor.tools").executable(tool, state.doc.path)
    if not executable then
        return
    end
    local projection = api.nvim_create_buf(false, true)
    local directory = vim.fs.dirname(state.doc.path)
    api.nvim_buf_set_name(
        projection,
        vim.fs.joinpath(directory, (".nvim-notebook-%d-%d.py"):format(vim.fn.getpid(), projection))
    )
    session = { state = state, buf = projection }
    sessions[state.buf] = session
    sync(session)
    local context = require("features.python.context").resolve(state.doc.path)
    session.id = vim.lsp.start({
        name = "notebook-python",
        cmd = { executable, "--stdio" },
        root_dir = directory,
        get_language_id = function()
            return "python"
        end,
        settings = {
            python = { pythonPath = context.executable },
            basedpyright = { analysis = { diagnosticMode = "openFilesOnly", typeCheckingMode = "standard" } },
        },
    }, {
        bufnr = projection,
        reuse_client = function()
            return false
        end,
    })
    api.nvim_create_autocmd("DiagnosticChanged", {
        buffer = projection,
        callback = function()
            session.diagnostics = vim.diagnostic.get(projection)
            diagnostics(session, session.diagnostics)
        end,
    })
    api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
        buffer = state.buf,
        once = true,
        callback = function()
            sessions[state.buf] = nil
            for editor in pairs(state.editor_cells) do
                vim.diagnostic.reset(ns, editor)
            end
            local client = session.id and vim.lsp.get_client_by_id(session.id)
            if client then
                client:stop()
            end
            if api.nvim_buf_is_valid(projection) then
                api.nvim_buf_delete(projection, { force = true })
            end
        end,
    })
    return session
end

function M.refresh(state)
    local session = sessions[state.buf]
    if session and not session.pending then
        session.pending = true
        vim.defer_fn(function()
            session.pending = false
            if sessions[state.buf] == session then
                sync(session)
            end
        end, 180)
    end
end

function M.request(buf, cursor, method, callback)
    local session = session_for(buf)
    local client = session and session.id and vim.lsp.get_client_by_id(session.id)
    if not client or not client.initialized then
        callback(nil)
        return
    end
    sync(session)
    local index = vim.b[buf].notebook_cell
    local span = session.spans[index]
    if not span then
        callback(nil)
        return
    end
    local line = api.nvim_buf_get_lines(buf, cursor[1] - 1, cursor[1], false)[1]
    local tick = api.nvim_buf_get_changedtick(buf)
    local version = api.nvim_buf_get_changedtick(session.buf)
    local ok, id = client:request(method, {
        textDocument = { uri = uri_api.from_buf(session.buf) },
        position = {
            line = span.first + cursor[1] - 1,
            character = vim.str_utfindex(line, client.offset_encoding, cursor[2], false),
        },
    }, function(err, result)
        if
            err
            or not api.nvim_buf_is_valid(buf)
            or api.nvim_buf_get_changedtick(buf) ~= tick
            or sessions[session.state.buf] ~= session
            or api.nvim_buf_get_changedtick(session.buf) ~= version
        then
            callback(nil)
        else
            callback(result, session, client)
        end
    end, session.buf)
    if not ok then
        callback(nil)
    end
    return function()
        if id then
            client:cancel_request(id)
        end
    end
end

function M.definition()
    local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
    M.request(buf, api.nvim_win_get_cursor(win), "textDocument/definition", function(result, session, client)
        if api.nvim_get_current_win() ~= win or api.nvim_get_current_buf() ~= buf then
            return
        end
        local location = result and (result.uri and result or result[1])
        if not location then
            vim.notify "No notebook definition found"
            return
        end
        local uri = location.targetUri or location.uri
        if uri == uri_api.from_buf(session.buf) then
            local position = (location.targetSelectionRange or location.range).start
            for index, span in pairs(session.spans) do
                if position.line >= span.first and position.line < span.last then
                    local editor = require("notebook").edit_at(session.state.buf, index)
                    local row = position.line - span.first
                    local line = api.nvim_buf_get_lines(editor, row, row + 1, false)[1]
                    api.nvim_win_set_cursor(
                        0,
                        { row + 1, vim.str_byteindex(line, client.offset_encoding, position.character, false) }
                    )
                    return
                end
            end
        else
            vim.lsp.util.show_document(location, client.offset_encoding, { focus = true })
        end
    end)
end

function M.setup()
    api.nvim_create_autocmd({ "BufEnter", "FileType", "TextChanged", "TextChangedI" }, {
        group = api.nvim_create_augroup("NotebookPython", { clear = true }),
        callback = function(args)
            if not vim.b[args.buf].notebook_cell or vim.bo[args.buf].filetype ~= "python" then
                return
            end
            local buf = args.buf
            vim.schedule(function()
                if not api.nvim_buf_is_valid(buf) then
                    return
                end
                local session = session_for(buf)
                if session then
                    if session.diagnostics then
                        diagnostics(session, session.diagnostics)
                    end
                    M.refresh(session.state)
                end
            end)
            vim.keymap.set("n", "K", require("editor.notebook_runtime").hover, {
                buffer = args.buf,
                desc = "Notebook Python hover",
            })
            vim.keymap.set("n", "<leader>mg", M.definition, { buffer = args.buf, desc = "Notebook Python definition" })
        end,
    })
end

M.empty = empty
return M
