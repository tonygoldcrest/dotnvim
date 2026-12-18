return {
	{ "tpope/vim-sleuth" },
	{
		"christoomey/vim-tmux-navigator",
		enabled = vim.env.TMUX ~= nil and vim.env.TMUX ~= "",
	},
	{
		"baggiponte/rex-navigator.nvim",
		main = "rex-navigator",
		lazy = false,
		config = function()
			local nav = require("rex-navigator")
			nav.setup({})

			-- Rex 1.0+ sets REX_BLOCK without REX_SESSION; rex-navigator.nvim checks
			-- REX_SESSION and passes `-s $REX_SESSION`. Fall back to REX_BLOCK until
			-- upstream updates.
			local has_block = vim.env.REX_BLOCK ~= nil and vim.env.REX_BLOCK ~= ""
			local has_session = vim.env.REX_SESSION ~= nil and vim.env.REX_SESSION ~= ""
			if has_block and not has_session and vim.fn.maparg("<C-h>", "n") == "" then
				local directions = {
					h = { name = "Left", direction = "left" },
					j = { name = "Down", direction = "down" },
					k = { name = "Up", direction = "up" },
					l = { name = "Right", direction = "right" },
				}
				local handoff_script = [[
if not rex.block_id or rex.block_id == '' then
  error('missing source block', 0)
end
local view, err = rex.session.view({})
if not view or err then
  error(err or 'session.view returned no view', 0)
end
if not view.active_window_id then
  return
end
for _, window in ipairs(view.windows or {}) do
  if window.window_id == view.active_window_id and window.focused_block_id == rex.block_id then
    local result, focus_err = rex.session.focus_direction({ direction = rex.args.direction, wrap = rex.args.wrap })
    if not result or focus_err then
      error(focus_err or 'session.focus_direction returned no result', 0)
    end
    return
  end
end
]]
				nav.navigate = function(dir)
					local target = assert(directions[dir], "rex-navigator: expected h, j, k, or l")
					if vim.fn.getcmdwintype() ~= "" then
						return false
					end
					local win = vim.api.nvim_get_current_win()
					vim.cmd.wincmd(dir)
					if vim.api.nvim_get_current_win() ~= win then
						return true
					end
					local cmd = {
						nav.executable(),
						"--autostart=false",
						"--timeout",
						"2s",
						"do",
						"-b",
						vim.env.REX_BLOCK,
						"-e",
						handoff_script,
						"direction=" .. target.direction,
						"wrap=true",
					}
					local ok, res = pcall(function()
						return vim.system(cmd, { text = true }):wait(3000)
					end)
					if not ok or not res or res.code ~= 0 then
						local msg = ok and (res and res.stderr or "unknown error") or tostring(res)
						vim.notify("rex-navigator: " .. msg, vim.log.levels.WARN)
						return false
					end
					return true
				end

				for key, target in pairs(directions) do
					local dir = key
					local command = "RexNavigate" .. target.name
					local plug = "<Plug>(" .. command .. ")"
					vim.keymap.set("n", "<C-" .. key .. ">", plug, {
						silent = true,
						desc = "Navigate " .. target.direction .. " through Neovim and Rex",
					})
					vim.keymap.set("t", "<C-" .. key .. ">", function()
						if vim.bo.filetype == "fzf" then
							return "<C-" .. dir .. ">"
						end
						return "<C-\\><C-n><Cmd>" .. command .. "<CR>"
					end, { expr = true, silent = true, desc = "Navigate " .. target.direction .. " through Neovim and Rex" })
				end
			end
		end,
	},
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
