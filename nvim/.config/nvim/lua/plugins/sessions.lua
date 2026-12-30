return {
    {
        "folke/persistence.nvim",
        lazy = false,
        config = function()
            local persistence = require("persistence")

            local auto_load_enabled = true

            persistence.setup({
                dir = vim.fn.expand(vim.fn.stdpath("data") .. "/sessions/"),
                -- Remove "folds" to prevent issues with unloaded buffers
                options = { "buffers", "curdir", "tabpages", "winsize", "skiprtp" },
                save_empty = false,
            })

            -- Clean session state before saving (prevents session bloat)
            vim.api.nvim_create_autocmd("User", {
                pattern = "PersistenceSavePre",
                callback = function()
                    -- Close special buffers that shouldn't be persisted
                    pcall(vim.cmd, "Neotree close")
                    pcall(vim.cmd, "DiffviewClose")

                    -- Close all floating windows
                    for _, win in ipairs(vim.api.nvim_list_wins()) do
                        local config = vim.api.nvim_win_get_config(win)
                        if config.relative ~= "" then
                            pcall(vim.api.nvim_win_close, win, true)
                        end
                    end

                    -- Remove invalid/deleted file buffers (do this BEFORE persistence saves)
                    local bufs_to_delete = {}
                    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
                        if vim.api.nvim_buf_is_valid(buf) then
                            local name = vim.api.nvim_buf_get_name(buf)
                            local buftype = vim.api.nvim_get_option_value("buftype", { buf = buf })
                            local filetype = vim.api.nvim_get_option_value("filetype", { buf = buf })

                            -- Skip special buffer types
                            if buftype ~= "" then
                                goto continue
                            end

                            -- Skip dashboard/startup buffers
                            if filetype == "dashboard" or filetype == "alpha" or filetype == "starter" then
                                table.insert(bufs_to_delete, buf)
                                goto continue
                            end

                            -- Delete buffers for files that no longer exist
                            if name ~= "" and vim.fn.filereadable(name) == 0 and not name:match("^%w+://") then
                                table.insert(bufs_to_delete, buf)
                            end
                        end
                        ::continue::
                    end

                    -- Delete collected buffers after iteration completes
                    for _, buf in ipairs(bufs_to_delete) do
                        pcall(vim.api.nvim_buf_delete, buf, { force = true })
                    end
                end,
            })

            -- Auto-load session on startup (only when appropriate)
            -- NOTE: Prefer using dashboard (<leader>db) to load sessions interactively
            vim.api.nvim_create_autocmd("VimEnter", {
                nested = true, -- Allow nested autocmds to fire during session load
                callback = function()
                    if not auto_load_enabled then
                        return
                    end

                    -- Skip if nvim was opened with arguments (files/dirs)
                    if vim.fn.argc() > 0 then
                        return
                    end

                    local cwd = vim.fn.getcwd()
                    local home = vim.fn.expand("~")

                    -- Don't auto-load in home or root directories
                    if cwd == home or cwd == "/" then
                        return
                    end

                    -- Only act on the untouched startup buffer. argc() is 0 for `cmd | nvim`,
                    -- `nvim -q errors.txt`, `nvim -t tag` and `nvim +cmd`, which may already
                    -- have filled or replaced it (or opened a float); leave those alone.
                    if
                        vim.bo.modified
                        or vim.api.nvim_buf_line_count(0) > 1
                        or vim.api.nvim_buf_get_name(0) ~= ""
                        or vim.bo.buftype ~= ""
                        or vim.api.nvim_win_get_config(0).relative ~= ""
                    then
                        return
                    end

                    -- Check if session exists before loading
                    local session_file = persistence.current()
                    if session_file and vim.fn.filereadable(session_file) == 1 then
                        local ok, err = pcall(persistence.load)
                        if not ok then
                            vim.notify("Failed to load session: " .. tostring(err), vim.log.levels.WARN)
                        end
                        return
                    end

                    -- No session (e.g. new git branch): resume the last file edited in this
                    -- project (git root, else cwd), so the dashboard only shows when there is
                    -- nothing to resume. Opening a file here makes snacks skip the dashboard.
                    local root = vim.fs.root(cwd, ".git")
                    if not root or root == home or root == "/" then
                        root = cwd
                    end
                    -- Compare resolved paths: oldfiles keeps the path a file was opened with
                    -- (e.g. via the ~/.config/nvim symlink), while getcwd() is physical
                    local prefix = (vim.uv.fs_realpath(root) or root) .. "/"
                    for _, entry in ipairs(vim.v.oldfiles) do
                        local file = vim.uv.fs_realpath(entry)
                        if
                            file
                            and vim.startswith(file, prefix)
                            and not file:find("/.git/", 1, true)
                            and vim.fn.filereadable(file) == 1
                        then
                            local ok, err = pcall(vim.cmd.edit, vim.fn.fnameescape(file))
                            if not ok then
                                vim.notify("Failed to open recent file: " .. tostring(err), vim.log.levels.WARN)
                            elseif vim.bo.filetype == "" then
                                -- :setf is a no-op inside VimEnter (did_filetype() is already set),
                                -- so the normal detection leaves ft empty; set it explicitly
                                local ft = vim.filetype.match({ buf = 0 })
                                if ft then
                                    vim.bo.filetype = ft
                                end
                            end
                            return
                        end
                    end
                end,
            })

            -- User commands for session management
            vim.api.nvim_create_user_command("PersistenceSave", function()
                persistence.save()
                vim.notify("Session saved", vim.log.levels.INFO)
            end, { desc = "Save current session" })

            vim.api.nvim_create_user_command("PersistenceLoad", function()
                persistence.load()
            end, { desc = "Load session for current directory" })

            vim.api.nvim_create_user_command("PersistenceSelect", function()
                persistence.select()
            end, { desc = "Select a session to load" })

            -- Diagnostic command: View session health and stats
            vim.api.nvim_create_user_command("SessionInfo", function()
                local session_file = persistence.current()
                if not session_file or vim.fn.filereadable(session_file) == 0 then
                    vim.notify("No session file found for current directory", vim.log.levels.WARN)
                    return
                end

                local lines = vim.fn.readfile(session_file)
                local buffers = {}
                local buf_count = 0

                for _, line in ipairs(lines) do
                    if line:match("^badd") then
                        buf_count = buf_count + 1
                        local path = line:match("badd %+%d+ (.+)") or line:match("badd (.+)")
                        if path then
                            local expanded = vim.fn.expand(path)
                            -- Check if it's a valid file (not directory, not non-existent)
                            local exists = vim.fn.filereadable(expanded) == 1
                            table.insert(buffers, { path = path, exists = exists })
                        end
                    end
                end

                local invalid = vim.tbl_filter(function(b) return not b.exists end, buffers)
                local file_size = vim.fn.getfsize(session_file)

                print(string.format("Session: %d lines, %d buffers, %.1f KB", #lines, buf_count, file_size / 1024))

                if #invalid > 0 then
                    print(string.format("\nWARNING: %d invalid/deleted files:", #invalid))
                    for i, b in ipairs(invalid) do
                        if i <= 10 then -- Limit output
                            print("  - " .. b.path)
                        end
                    end
                    if #invalid > 10 then
                        print(string.format("  ... and %d more", #invalid - 10))
                    end
                    print("\nRun :PersistenceSave to clean these up automatically")
                else
                    print("\nSession is clean! ✓")
                end
            end, { desc = "Show session file statistics" })
        end,
    },
}
