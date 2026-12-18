return {
	{
		"folke/sidekick.nvim",
		opts = function()
			local in_rex = vim.env.REX_BLOCK ~= nil and vim.fn.executable("rex") == 1
			return {
				-- Next Edit Suggestions need copilot-language-server (not configured here)
				-- flip to enabled = true after setting up the copilot LSP
				nes = { enabled = false },
				cli = {
					mux = {
						backend = in_rex and "rex" or nil,
						enabled = in_rex,
						create = "split",
						split = {
							vertical = true,
							size = 0.3,
						},
					},
					tools = {
						opencode = {
							-- global cli.json puts tabs on the left; keep them on top in Neovim
							env = {
								OPENCODE_CLI_CONFIG_CONTENT = '{"tabs":{"layout":"horizontal"}}',
							},
						},
					},
				},
			}
		end,
		config = function(_, opts)
			if vim.fn.executable("rex") == 1 then
				local Config = require("sidekick.config")
				local orig_validate = Config.validate
				Config.validate = function(key, t)
					if key == "cli.mux.backend" and type(t) == "table" and not vim.tbl_contains(t, "rex") then
						t = vim.list_extend(vim.deepcopy(t), { "rex" })
					end
					return orig_validate(key, t)
				end
				local Rex = require("config.sidekick_rex")
				require("sidekick.cli.session").register("rex", Rex)
				Rex.patch_cli()
			end
			require("sidekick").setup(opts)
		end,
		-- stylua: ignore
		keys = {
			{
				"<c-..>",
				function() require("sidekick.cli").focus() end,
				desc = "Sidekick Focus",
				mode = { "n", "t", "i", "x" },
			},
			{
				"<leader>ia", -- toggle CLI
				function() require("sidekick.cli").toggle() end,
				desc = "Sidekick Toggle CLI",
			},
			{
				"<leader>io", -- opencode directly
				function() require("sidekick.cli").toggle({ name = "opencode", focus = true }) end,
				desc = "Sidekick Toggle OpenCode",
			},
			{
				"<leader>is", -- select CLI
				function() require("sidekick.cli").select({ filter = { installed = true } }) end,
				desc = "Select CLI (installed only)",
			},
			{
				"<leader>id", -- detach session
				function() require("sidekick.cli").close() end,
				desc = "Detach a CLI Session",
			},
			{
				"<leader>it", -- send this
				function() require("sidekick.cli").send({ msg = "{this}" }) end,
				mode = { "x", "n" },
				desc = "Send This",
			},
			{
				"<leader>if", -- send file
				function() require("sidekick.cli").send({ msg = "{file}" }) end,
				desc = "Send File",
			},
			{
				"<leader>iv", -- send visual selection
				function() require("sidekick.cli").send({ msg = "{selection}" }) end,
				mode = { "x" },
				desc = "Send Visual Selection",
			},
			{
				"<leader>ip", -- prompt library
				function() require("sidekick.cli").prompt() end,
				mode = { "n", "x" },
				desc = "Sidekick Select Prompt",
			},
		},
	},
}
