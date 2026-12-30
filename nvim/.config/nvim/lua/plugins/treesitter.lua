-- return {
-- 	{
-- 		"nvim-treesitter/nvim-treesitter",
-- 		-- branch = "master",
-- 		build = ":TSUpdate",
-- 		lazy = false,
-- 		config = function()
-- 			local ts = require("nvim-treesitter")
--
-- 			ts.setup({
-- 				install_dir = vim.fn.stdpath("data") .. "/site",
-- 			})
--
-- 			local parsers = {
-- 				"lua",
-- 				"typescript",
-- 				"javascript",
-- 				"tsx",
-- 				"html",
-- 				"css",
-- 				"markdown",
-- 				"markdown_inline",
-- 			}
--
-- 			require("nvim-treesitter.install").install(parsers)
--
-- 			vim.api.nvim_create_autocmd("FileType", {
-- 				pattern = parsers,
-- 				callback = function()
-- 					vim.treesitter.start()
-- 				end,
-- 			})
--
-- 			vim.api.nvim_create_autocmd("FileType", {
-- 				pattern = parsers,
-- 				callback = function()
-- 					vim.bo.indentexpr = "v:lua.vim.treesitter.indentexpr()"
-- 				end,
-- 			})
--
-- 			-- MANUALLY ENABLE FOLDING
-- 			vim.api.nvim_create_autocmd("FileType", {
-- 				pattern = parsers,
-- 				callback = function()
-- 					vim.wo.foldmethod = "expr"
-- 					vim.wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
-- 					vim.wo.foldenable = false -- Start with folds open
-- 				end,
-- 			})
-- 		end,
-- 	},
--
-- 	{
-- 		"nvim-treesitter/nvim-treesitter-context",
-- 		dependencis = { "nvim-treesitter/nvim-treesitter" },
-- 		event = "BufReadPre",
-- 		config = function()
-- 			require("treesitter-context").setup({
-- 				enable = true,
-- 				max_lines = 0,
-- 				min_window_height = 0,
-- 				line_numbers = true,
-- 				multiline_threshold = 5,
-- 				trim_scope = "outer",
-- 				mode = "cursor",
-- 			})
-- 		end,
-- 	},
--
-- 	{
-- 		"windwp/nvim-ts-autotag",
-- 		event = "InsertEnter",
-- 		dependencies = { "nvim-treesitter/nvim-treesitter" },
-- 		opts = {
-- 			enable = true,
-- 			filetypes = { "html", "xml", "tsx", "javascriptreact", "typescriptreact" },
-- 		},
-- 	},
-- }

-- norg is not listed: neorg ships its parser via luarocks (tree-sitter-norg)
local parsers = {
	"lua",
	"typescript",
	"javascript",
	"tsx",
	"html",
	"css",
	"markdown",
	"markdown_inline",
	"python",
	"json",
	"bash",
	"yaml",
}

return {
	{
		-- `main` is the maintained branch; `master` is frozen and breaks on Neovim 0.12+
		-- (markdown injections error with "attempt to call method 'range'").
		-- It doesn't support lazy-loading: it only provides parsers and queries, and
		-- highlighting is started per buffer by the FileType autocmd below.
		"nvim-treesitter/nvim-treesitter",
		branch = "main",
		build = ":TSUpdate",
		lazy = false,
		config = function()
			-- Async; skips parsers that are already installed
			require("nvim-treesitter").install(parsers)

			vim.api.nvim_create_autocmd("FileType", {
				group = vim.api.nvim_create_augroup("UserTreesitter", { clear = true }),
				callback = function(args)
					-- Match on the parser, not the filetype (typescriptreact -> tsx), and only
					-- where one is installed, like master's highlight/indent `enable = true`
					local lang = vim.treesitter.language.get_lang(args.match)
					if not lang or not vim.treesitter.language.add(lang) then
						return
					end
					if not pcall(vim.treesitter.start, args.buf, lang) then
						return
					end
					-- Checking for the query file avoids compiling it just to test existence
					if #vim.treesitter.query.get_files(lang, "indents") > 0 then
						vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
					end
				end,
			})
		end,
	},

	{
		"nvim-treesitter/nvim-treesitter-context",
		-- Only visible after scrolling, so keep it off the first-draw path
		event = "VeryLazy",
		config = function()
			require("treesitter-context").setup({
				enable = true,
				max_lines = 0,
				min_window_height = 0,
				line_numbers = true,
				multiline_threshold = 5,
				trim_scope = "outer",
				mode = "cursor",
			})
		end,
	},

	{
		"windwp/nvim-ts-autotag",
		event = "InsertEnter",
		opts = {
			enable = true,
			filetypes = { "html", "xml", "tsx", "javascriptreact", "typescriptreact" },
		},
	},
}
