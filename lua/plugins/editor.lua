return {
	{ "tpope/vim-sleuth" },
	{ "christoomey/vim-tmux-navigator" },
	{
		"stevearc/quicker.nvim",
		ft = "qf",
		opts = {
			keys = {
				{ "<C-s>", "<C-w><CR>", desc = "Open in horizontal split" },
				{
					"<C-v>",
					function()
						local qf_win = vim.api.nvim_get_current_win()
						local idx = vim.fn.getqflist({ idx = 0 }).idx
						local entry = vim.fn.getqflist()[idx]
						if not entry then return end
						local bufnr = entry.bufnr
						if bufnr == 0 and entry.filename then
							bufnr = vim.fn.bufadd(entry.filename)
							vim.fn.bufload(bufnr)
						end
						if bufnr == 0 then return end
						local target_win = nil
						for _, w in ipairs(vim.api.nvim_list_wins()) do
							if vim.bo[vim.api.nvim_win_get_buf(w)].filetype ~= "qf" then
								target_win = w
								break
							end
						end
						if not target_win then return end
						vim.api.nvim_set_current_win(target_win)
						vim.cmd("vsplit")
						vim.api.nvim_win_set_buf(0, bufnr)
						if entry.lnum > 0 then
							vim.api.nvim_win_set_cursor(0, { entry.lnum, math.max(0, (entry.col or 1) - 1) })
						end
						vim.api.nvim_set_current_win(qf_win)
					end,
					desc = "Open in vertical split",
				},
				{ ">", function() require("quicker").expand({ before = 2, after = 2, add_to_existing = true }) end, desc = "Expand context" },
				{ "<", function() require("quicker").collapse() end, desc = "Collapse context" },
			},
		},
	},
}
