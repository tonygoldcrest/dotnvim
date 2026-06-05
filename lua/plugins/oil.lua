function _G.get_oil_winbar()
	local bufnr = vim.api.nvim_win_get_buf(vim.g.statusline_winid)
	local dir = require("oil").get_current_dir(bufnr)
	if dir then
		return vim.fn.fnamemodify(dir, ":~")
	else
		return vim.api.nvim_buf_get_name(0)
	end
end

return {
	{
		'stevearc/oil.nvim',
		opts = {
			columns = {
				"icon",
				"permissions",
				"size",
				"mtime",
			},
			win_options = {
				winbar = "%!v:lua.get_oil_winbar()",
			},
			view_options = {
				show_hidden = false,
			},
			keymaps = {
				["q"] = "actions.close",
				["<C-g>"] = {
					callback = function()
						Snacks.input({ prompt = "Go to path: ", completion = "dir", default = require("oil").get_current_dir() }, function(path)
							if path and path ~= "" then
								require("oil").open(vim.fn.expand(path))
							end
						end)
					end,
					desc = "Go to path",
				},
			},
		},
		dependencies = { { "nvim-mini/mini.icons", opts = {} } },
		lazy = false,
		keys = {
			{ "<leader>o", "<cmd>Oil<cr>", desc = "Open oil" }
		}
	}
}
