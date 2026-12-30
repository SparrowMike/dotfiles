vim.g.mapleader = " "
vim.g.maplocalleader = ","

-- Mason normally adds this in setup(); doing it here lets mason stay unloaded until :Mason
vim.env.PATH = vim.fn.stdpath("data") .. "/mason/bin:" .. vim.env.PATH

-- UI Settings
vim.opt.nu = true
vim.opt.relativenumber = true
vim.opt.cursorline = true
vim.opt.termguicolors = true
vim.opt.signcolumn = "yes"
vim.opt.colorcolumn = "100"
vim.opt.scrolloff = 8
vim.opt.sidescrolloff = 8
vim.opt.mouse = "a"

-- Indentation
vim.opt.tabstop = 2
vim.opt.softtabstop = 2
vim.opt.shiftwidth = 2
vim.opt.expandtab = true
vim.opt.smartindent = true
vim.opt.breakindent = true

-- File-specific indentation
vim.api.nvim_create_autocmd("FileType", {
	pattern = "lua",
	callback = function()
		vim.bo.shiftwidth = 4
		vim.bo.tabstop = 4
		vim.bo.softtabstop = 4
		vim.bo.expandtab = true
	end,
})

-- Text display
vim.opt.wrap = false
vim.opt.linebreak = true
vim.opt.list = true
-- vim.opt.listchars = {
-- 	tab = "→ ",
-- 	trail = "·",
-- 	extends = "›",
-- 	precedes = "‹",
-- }
vim.opt.spelllang = "en_us"

-- File handling
vim.opt.swapfile = false
vim.opt.backup = false
vim.opt.autoread = true

-- Auto-reload files changed externally (e.g., by Claude)
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter" }, {
    callback = function()
        if vim.fn.getcmdwintype() == "" then
            vim.cmd("checktime")
        end
    end,
})
-- A Neovim killed mid-write (closed terminal, crash) leaves main.shada.tmp.X behind. Once all
-- 26 slots exist, ShaDa stops saving history/oldfiles (E138), so clear ones older than a day.
-- Deferred to stay off the startup path; a live write is never a day old.
vim.defer_fn(function()
    local dir = vim.fn.stdpath("state") .. "/shada"
    local cutoff = os.time() - 24 * 60 * 60
    local ok, iter = pcall(vim.fs.dir, dir)
    if not ok then
        return
    end
    for name, kind in iter do
        if kind == "file" and name:match("%.tmp%.%a$") then
            local path = dir .. "/" .. name
            local stat = vim.uv.fs_stat(path)
            if stat and stat.mtime.sec < cutoff then
                os.remove(path)
            end
        end
    end
end, 2000)

vim.opt.undodir = os.getenv("HOME") .. "/.vim/undodir"

-- Neovim never expires undo files. An undo file is rewritten on every save, so this only drops
-- history for files not saved in 30 days. A stamp file limits the scan to once a day.
vim.defer_fn(function()
    local max_age = 30 * 24 * 60 * 60
    local now = os.time()
    local stamp = vim.fn.stdpath("state") .. "/undo-prune.stamp"
    local stamp_stat = vim.uv.fs_stat(stamp)
    if stamp_stat and now - stamp_stat.mtime.sec < 24 * 60 * 60 then
        return
    end

    local dir = vim.opt.undodir:get()[1]
    local ok, iter = pcall(vim.fs.dir, dir)
    if not ok then
        return
    end
    for name, kind in iter do
        -- Undo files are named after the full path with "/" replaced by "%"
        if kind == "file" and name:sub(1, 1) == "%" then
            local path = dir .. "/" .. name
            local stat = vim.uv.fs_stat(path)
            if stat and now - stat.mtime.sec > max_age then
                os.remove(path)
            end
        end
    end

    local f = io.open(stamp, "w")
    if f then
        f:close()
    end
end, 2500)
vim.opt.undofile = true
vim.opt.updatetime = 600
vim.opt.timeoutlen = 300

-- Search
vim.opt.hlsearch = false
vim.opt.incsearch = true
vim.opt.ignorecase = true
vim.opt.smartcase = true

-- Splits
vim.opt.splitright = true
vim.opt.splitbelow = true
vim.opt.splitkeep = "screen"

-- Completion
vim.opt.completeopt = { "menu", "menuone", "noselect" }
vim.opt.pumheight = 10

-- Clipboard
vim.opt.clipboard = "unnamedplus"

vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99
vim.opt.foldenable = true

-- Session options
vim.opt.sessionoptions = "blank,buffers,curdir,folds,help,tabpages,winsize,winpos,terminal,localoptions"

-- Additional settings
vim.opt.isfname:append("@-@")
vim.opt.virtualedit = "block"
vim.opt.inccommand = "split"

vim.opt.formatoptions:remove({ "c", "r", "o" })

-- Better diff mode
vim.opt.diffopt:append({ "linematch:60", "algorithm:histogram" })

vim.g.netrw_bufsettings = "noma nomod nu rnu nobl nowrap ro"
