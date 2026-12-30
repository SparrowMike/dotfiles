return {
	{
		"stevearc/conform.nvim",
		event = { "BufReadPost", "BufNewFile" },
		cmd = { "ConformInfo" },
		config = function()
			require("conform").setup({
				formatters_by_ft = {
					-- JS/TS: ESLint with stylistic rules
					javascript = { "eslint_d" },
					javascriptreact = { "eslint_d" },
					typescript = { "eslint_d" },
					typescriptreact = { "eslint_d" },
					vue = { "eslint_d" },
					-- Style files: Keep Prettier for non-JS files
					css = { "prettierd" },
					scss = { "prettierd" },
					less = { "prettierd" },
					html = { "prettierd" },
					json = { "prettierd" },
					jsonc = { "prettierd" },
					yaml = { "prettierd" },
					markdown = { "prettierd" },
					-- Python: ruff for formatting and import sorting
					python = { "ruff_format", "ruff_organize_imports" },
					-- Other
					lua = { "stylua" },
				},

				-- Better performance: only run formatters when config exists
				formatters = {
					prettierd = {
						condition = function(self, ctx)
							return vim.fs.find({
								".prettierrc",
								".prettierrc.json",
								".prettierrc.js",
								".prettierrc.yml",
								".prettierrc.yaml",
								"prettier.config.js",
								"package.json", -- Often has prettier config
							}, { path = ctx.filename, upward = true })[1]
						end,
					},
					eslint_d = {
						condition = function(self, ctx)
							return vim.fs.find({
								".eslintrc",
								".eslintrc.js",
								".eslintrc.json",
								".eslintrc.yml",
								".eslintrc.yaml",
								"eslint.config.js",
								"eslint.config.mjs",
							}, { path = ctx.filename, upward = true })[1]
						end,
						-- Ensure we're using --fix
						args = { "--fix-to-stdout", "--stdin", "--stdin-filename", "$FILENAME" },
					},
					-- Ruff: prefer the project's own ruff (projects pin different versions, and
					-- formatter output changes between them); Mason's ruff is the fallback
					ruff_format = {
						command = require("conform.util").find_executable({ ".venv/bin/ruff", "venv/bin/ruff" }, "ruff"),
					},
					ruff_organize_imports = {
						command = require("conform.util").find_executable({ ".venv/bin/ruff", "venv/bin/ruff" }, "ruff"),
					},
				},

				-- Show errors when formatting fails
				notify_on_error = true,
			})

			-- Helper for Tailwind sorting with better error handling (original approach)
			local function sort_tailwind()
				local ok, result = pcall(function()
					-- Try tailwind-tools first (if you have it)
					local has_tw_tools, tw_tools = pcall(require, "tailwind-tools")
					if has_tw_tools and tw_tools.sort then
						tw_tools.sort()
					else
						-- Fallback to built-in command
						vim.cmd("TailwindSort")
					end
				end)
				if not ok then
					vim.notify("Tailwind sort failed: " .. tostring(result), vim.log.levels.WARN)
				end
			end

			vim.keymap.set("n", "<leader>lx", function()
				vim.lsp.buf.code_action({
					filter = function(action)
						-- Fix all available from any LSP
						return action.kind and action.kind:match("^source%.fixAll")
					end,
					apply = true,
				})
			end, { desc = "Fix all (code actions)" })

			vim.keymap.set("n", "<leader>ll", function()
				require("conform").format({
					async = true,
					timeout_ms = 3000,
				}, function(err)
					if not err then
						vim.defer_fn(sort_tailwind, 100)
					else
						vim.notify("Format failed: " .. err, vim.log.levels.ERROR)
					end
				end)
			end, { desc = "Format (with fixes) + sort Tailwind" })

			vim.keymap.set({ "n", "v" }, "<leader>lf", function()
				require("conform").format({
					async = true,
					timeout_ms = 3000,
				})
			end, { desc = "Format code" })

			vim.keymap.set("n", "<leader>st", sort_tailwind, { desc = "Sort Tailwind classes" })

			-- Visual mode Tailwind sort (original approach)
			vim.keymap.set("v", "<leader>st", function()
				local ok, result = pcall(function()
					local has_tw_tools, tw_tools = pcall(require, "tailwind-tools")
					if has_tw_tools and tw_tools.sort then
						-- Use visual selection
						tw_tools.sort({
							start_line = vim.fn.line("'<"),
							end_line = vim.fn.line("'>"),
						})
					else
						-- Fallback command
						vim.cmd("'<,'>TailwindSortSelection")
					end
				end)
				if not ok then
					vim.notify("Tailwind sort selection failed: " .. tostring(result), vim.log.levels.WARN)
				end
			end, { desc = "Sort Tailwind classes in selection" })

			-- Auto-stop tailwind LSP clients on exit to prevent zombies
			vim.api.nvim_create_autocmd("VimLeavePre", {
				callback = function()
					-- Only stop LSP clients attached to this instance (non-blocking)
					for _, client in ipairs(vim.lsp.get_clients()) do
						if client.name == "tailwindcss" then
							client:stop()
						end
					end
				end,
			})

			-- Emergency command to stop runaway LSP clients
			vim.api.nvim_create_user_command("KillTailwindLSP", function()
				local count = 0
				for _, client in ipairs(vim.lsp.get_clients()) do
					if client.name == "tailwindcss" then
						client:stop()
						count = count + 1
					end
				end
				vim.notify("Stopped " .. count .. " Tailwind LSP client(s)", vim.log.levels.INFO)
			end, { desc = "Stop all Tailwind LSP clients" })
		end,
	},

	-- Enhanced tailwind-tools.nvim (for sorting without LSP)
	{
		"luckasRanarison/tailwind-tools.nvim",
		name = "tailwind-tools",
		ft = {
			"html", "css", "scss", "less", "javascript", "javascriptreact", "typescript", "typescriptreact",
			"vue", "svelte", "astro", "mdx", "php", "htmldjango", "heex",
		},
		build = ":UpdateRemotePlugins",
		dependencies = { "nvim-treesitter/nvim-treesitter" },
		config = function()
			-- All patches below must run before setup(), which captures these functions.
			local tw_lsp = require("tailwind-tools.lsp")

			-- Upstream bug: its LspAttach handler re-attaches on *every* server's attach once a
			-- tailwindcss client exists, stacking duplicate autocmds per buffer.
			if type(tw_lsp.on_attach) == "function" then
				tw_lsp.on_attach_cb = function(args)
					local client = vim.lsp.get_client_by_id(args.data.client_id)
					if client and client.name == "tailwindcss" then
						tw_lsp.on_attach(client, args.buf)
					end
				end
			end

			-- The plugin is unmaintained (last commit 2025-05) and sorts with `client.request(...)`,
			-- deprecated since Neovim 0.12 and slated for removal. While a sort runs, hand it
			-- tailwind clients whose dot-style calls forward to the `client:request(...)` methods.
			local function method_style(client)
				return setmetatable({
					request = function(...)
						return client:request(...)
					end,
					request_sync = function(...)
						return client:request_sync(...)
					end,
				}, { __index = client })
			end
			local function with_method_style_clients(fn)
				return function(...)
					local get_clients = vim.lsp.get_clients
					vim.lsp.get_clients = function(filter)
						local clients = get_clients(filter)
						if filter and filter.name == "tailwindcss" then
							return vim.tbl_map(method_style, clients)
						end
						return clients
					end
					local ok, err = pcall(fn, ...)
					vim.lsp.get_clients = get_clients
					if not ok then
						error(err, 0)
					end
				end
			end
			for _, name in ipairs({ "sort_classes", "sort_selection" }) do
				if type(tw_lsp[name]) == "function" then
					tw_lsp[name] = with_method_style_clients(tw_lsp[name])
				end
			end

			require("tailwind-tools").setup({
				-- DO NOT use the heavy LSP server
				server = {
					override = false, -- Critical: don't start the problematic LSP
				},
				-- Neovim 0.12+ highlights LSP document colors itself (see lsp.lua); leaving this on
				-- drew every color twice and used the deprecated request API
				document_color = {
					enabled = false,
				},
				conceal = {
					enabled = false, -- Keep disabled for performance
				},
			})
		end,
	},
}
