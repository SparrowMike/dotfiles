return {
	{
		"williamboman/mason.nvim",
		cmd = { "Mason", "MasonInstall", "MasonUpdate", "MasonUninstall", "MasonUninstallAll", "MasonLog" },
		opts = {},
		config = function(_, opts)
			require("mason").setup(opts)
			-- Installs anything missing from ensure_installed whenever Mason is opened
			require("lazy").load({ plugins = { "mason-lspconfig.nvim" } })
		end,
	},
	{
		-- Loads only with Mason (see above) or :LspInstall. On BufReadPre it cost ~70ms per
		-- file open just to read the package registry; servers are found via the mason/bin
		-- PATH entry in options.lua instead.
		-- Trade-off: ensure_installed no longer runs on file open. On a new machine, or after
		-- adding a server below, run :Mason once to install what's missing.
		-- Each cmd must be listed by one plugin only: lazy.nvim deletes a shared cmd stub after
		-- the second plugin loads, which removed the real :Mason command.
		"williamboman/mason-lspconfig.nvim",
		dependencies = { "williamboman/mason.nvim" },
		cmd = { "LspInstall", "LspUninstall" },
		opts = {
			-- Servers are enabled explicitly with vim.lsp.enable below
			automatic_enable = false,
			ensure_installed = {
				"lua_ls",
				"ts_ls",
				"rust_analyzer",
				"cssls",
				"html",
				"bashls",
				"jsonls",
				"eslint",
				"emmet_ls",
				"pyright",
				"ruff",
			},
			automatic_installation = false,
		},
	},
	{
		"neovim/nvim-lspconfig",
		event = { "BufReadPre", "BufNewFile" },
		init = function()
			-- On Nvim 0.12+ lspconfig skips its :Lsp* commands in favor of the built-in :lsp.
			-- Keep the old names as aliases so muscle memory keeps working.
			if vim.fn.exists(":lsp") ~= 2 then
				return
			end
			local function alias(name, rhs, desc, nargs)
				if vim.fn.exists(":" .. name) ~= 2 then
					vim.api.nvim_create_user_command(name, rhs, { desc = desc, nargs = nargs })
				end
			end
			alias("LspInfo", "checkhealth vim.lsp", "Alias for :checkhealth vim.lsp")
			alias("LspLog", function()
				vim.cmd.tabnew(vim.lsp.log.get_filename())
			end, "Open the LSP log")
			alias("LspRestart", function(opts)
				vim.cmd("lsp restart " .. opts.args)
			end, "Alias for :lsp restart", "?")
			alias("LspStop", function(opts)
				vim.cmd("lsp stop " .. opts.args)
			end, "Alias for :lsp stop", "?")
			alias("LspStart", function(opts)
				vim.cmd("lsp enable " .. opts.args)
			end, "Alias for :lsp enable", "?")

			-- Built-in LSP color highlighting (on by default since 0.12) replaces tailwind-tools'
			-- previews; foreground matches the style used before
			if vim.lsp.document_color then
				vim.lsp.document_color.enable(true, nil, { style = "foreground" })
			end
		end,
		dependencies = { "hrsh7th/cmp-nvim-lsp" },
		config = function()
			vim.diagnostic.config({
				signs = {
					text = {
						[vim.diagnostic.severity.ERROR] = "✘",
						[vim.diagnostic.severity.WARN] = "",
						[vim.diagnostic.severity.HINT] = "",
						[vim.diagnostic.severity.INFO] = "ℹ",
					},
				},
				virtual_text = true,
				underline = true,
				severity_sort = true,
				float = {
					border = "rounded",
					source = true,
					header = "",
					prefix = "",
				},
			})

			local capabilities = require("cmp_nvim_lsp").default_capabilities()

			local function filter_react_dts(items)
				return vim.tbl_filter(function(item)
					return not string.match(item.filename or "", "react/index.d.ts")
				end, items)
			end

			local function custom_on_list(options)
				local items = filter_react_dts(options.items)
				vim.fn.setqflist({}, " ", { title = options.title, items = items, context = options.context })
				if #items == 1 then
					vim.cmd.cfirst()
				else
					vim.cmd.copen()
				end
			end

			-- Reference highlighting under the cursor is done by snacks.words (snacks.lua).
			-- A second CursorHold/CursorMoved pair here doubled the LSP requests and cleared
			-- snacks' highlights on every cursor move.
			vim.api.nvim_create_autocmd("LspAttach", {
				group = vim.api.nvim_create_augroup("UserLspAttach", { clear = true }),
				callback = function(args)
					local bufnr = args.buf
					local client = vim.lsp.get_client_by_id(args.data.client_id)
					if not client then
						return
					end

					if client:supports_method("textDocument/inlayHint") then
						vim.lsp.inlay_hint.enable(false, { bufnr = bufnr })
					end

					local map = function(mode, lhs, rhs, desc)
						vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, remap = false, desc = desc })
					end

					map("n", "gd", function()
						vim.lsp.buf.definition({ on_list = custom_on_list })
					end, "Go to definition")
					map("n", "gD", vim.lsp.buf.declaration, "Go to declaration")
					map("n", "gi", vim.lsp.buf.implementation, "Go to implementation")
					map("n", "td", vim.lsp.buf.type_definition, "Go to type definition")
					map("n", "<leader>vws", vim.lsp.buf.workspace_symbol, "Workspace symbols")
					map("n", "<leader>vd", vim.diagnostic.open_float, "Open diagnostic float")
					map("n", "[d", function()
						vim.diagnostic.jump({ count = -1, float = true })
					end, "Go to previous diagnostic")
					map("n", "]d", function()
						vim.diagnostic.jump({ count = 1, float = true })
					end, "Go to next diagnostic")
					map("n", "<leader>ca", vim.lsp.buf.code_action, "Code actions")
					map("n", "<leader>vrr", vim.lsp.buf.references, "Show references")
					map("n", "<leader>vrn", vim.lsp.buf.rename, "Rename symbol")
					map("n", "H", vim.lsp.buf.signature_help, "LSP Signature help")
					map("n", "<leader>wr", function()
						local seen = {}
						for _, folder in ipairs(vim.lsp.buf.list_workspace_folders()) do
							seen[folder] = true
						end
						print(vim.inspect(vim.tbl_keys(seen)))
					end, "List workspace folders")
				end,
			})

			vim.api.nvim_create_autocmd("LspDetach", {
				group = vim.api.nvim_create_augroup("UserLspDetach", { clear = true }),
				callback = function(args)
					vim.api.nvim_clear_autocmds({ group = hl_group, buffer = args.buf })
				end,
			})

			vim.lsp.config("*", { capabilities = capabilities })

			vim.lsp.config("lua_ls", {
				settings = {
					Lua = {
						runtime = { version = "LuaJIT" },
						diagnostics = { globals = { "vim" } },
						workspace = {
							checkThirdParty = false,
							library = vim.api.nvim_get_runtime_file("", true),
						},
						telemetry = { enable = false },
					},
				},
			})

			local ts_inlay_hints = {
				includeInlayParameterNameHints = "all",
				includeInlayParameterNameHintsWhenArgumentMatchesName = true,
				includeInlayFunctionParameterTypeHints = true,
				includeInlayVariableTypeHints = true,
				includeInlayVariableTypeHintsWhenTypeMatchesName = true,
				includeInlayPropertyDeclarationTypeHints = true,
				includeInlayFunctionLikeReturnTypeHints = true,
				includeInlayEnumMemberValueHints = true,
			}

			vim.lsp.config("ts_ls", {
				filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
				settings = {
					typescript = { inlayHints = ts_inlay_hints },
					javascript = { inlayHints = ts_inlay_hints },
					javascriptreact = { inlayHints = ts_inlay_hints },
					typescriptreact = { inlayHints = ts_inlay_hints },
				},
			})

			vim.lsp.config("eslint", {
				filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact", "vue" },
				on_attach = function(client, bufnr)
					local root_dir = vim.fs.root(bufnr, {
						".eslintrc",
						".eslintrc.js",
						".eslintrc.json",
						".eslintrc.yml",
						".eslintrc.yaml",
						"eslint.config.js",
						"eslint.config.mjs",
					})

					if not root_dir then
						client:stop()
						return
					end

					local local_binary = vim.fs.find("node_modules/.bin/eslint", { path = root_dir, upward = true })[1]
					if not local_binary and vim.fn.executable("eslint") ~= 1 then
						client:stop()
						return
					end
				end,
				settings = {
					codeActionOnSave = {
						enable = false,
						mode = "all",
					},
					format = false,
				},
			})

			vim.lsp.config("emmet_ls", {
				filetypes = {
					"css",
					"html",
					"javascript",
					"javascriptreact",
					"typescriptreact",
				},
				init_options = {
					html = {
						options = {
							["jsx.enabled"] = true,
							["bem.enabled"] = true,
						},
					},
				},
				on_attach = function(client, _)
					if client.server_capabilities.completionProvider then
						client.server_capabilities.completionProvider.triggerCharacters = { ">", "/", "}" }
					end
				end,
			})

			vim.lsp.enable({
				"lua_ls",
				"ts_ls",
				"rust_analyzer",
				"cssls",
				"html",
				"bashls",
				"jsonls",
				"eslint",
				"emmet_ls",
				"pyright",
				"ruff",
				-- Was auto-started by mason-lspconfig before; kept explicit so behavior doesn't change
				"tailwindcss",
			})
		end,
	},
}
