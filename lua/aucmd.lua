vim.api.nvim_create_autocmd(
	"FileType", {
		pattern = { "qf" },
		command = [[nnoremap <buffer> <CR> <CR>:cclose<CR>]]
	})

vim.api.nvim_create_autocmd("CursorMoved", {
	callback = function() vim.opt.hlsearch = false end,
})

-- Disable LSP document_color: its reload handler asserts on a stale client
-- (Neovim 0.12.1), crashing whenever a file is reloaded via checktime.
vim.api.nvim_create_autocmd("LspAttach", {
	callback = function()
		pcall(vim.lsp.document_color.enable, false)
	end,
})
