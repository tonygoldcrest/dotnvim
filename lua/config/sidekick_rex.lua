local Config = require("sidekick.config")
local Util = require("sidekick.util")

---@class sidekick.cli.muxer.Rex: sidekick.cli.Session
---@field rex_block_id string
---@field rex_pid? number
local M = {}
M.__index = M
M.external = true
M.priority = 10
M._spawned = {} ---@type table<string, boolean>

---@param cmd string[]
---@param opts? vim.SystemOpts|{notify?:boolean}
---@return table?
local function exec_json(cmd, opts)
	local _, out = Util.exec(cmd, opts)
	if not out or out == "" then
		return nil
	end
	local ok, decoded = pcall(vim.json.decode, out)
	if ok and type(decoded) == "table" then
		return decoded
	end
	return nil
end

---@param block_id string
---@return table?
local function block_process(block_id)
	return exec_json({ "rex", "block", "call", "-b", block_id, "process" }, { notify = false })
end

---@param info table?
---@return integer?
local function pick_pid(info)
	if not info then
		return nil
	end
	if type(info.foreground) == "table" and type(info.foreground.pid) == "number" then
		return info.foreground.pid
	end
	if type(info.ancestors) == "table" then
		for _, anc in ipairs(info.ancestors) do
			if type(anc) == "table" and type(anc.pid) == "number" and anc.user_id ~= 0 then
				return anc.pid
			end
		end
	end
	if type(info.child) == "table" and type(info.child.pid) == "number" then
		return info.child.pid
	end
	return nil
end

---@param info table?
---@return string?
local function pick_cwd(info)
	if not info then
		return nil
	end
	if type(info.foreground) == "table" and type(info.foreground.cwd) == "string" and info.foreground.cwd ~= "" then
		return vim.fs.normalize(info.foreground.cwd)
	end
	if type(info.ancestors) == "table" then
		for _, anc in ipairs(info.ancestors) do
			if type(anc) == "table" and type(anc.cwd) == "string" and anc.cwd ~= "" then
				return vim.fs.normalize(anc.cwd)
			end
		end
	end
	return nil
end

function M:init()
	self.external = true
	self.priority = 10
	if not self.started then
		self.mux_session = self.mux_session or self.sid
	end
end

---@return sidekick.cli.terminal.Cmd?
function M:attach() end

---@param ret string[]
function M:add_cmd(ret)
	local unset = {} ---@type string[]
	for key, value in pairs(self.tool.env or {}) do
		if value == false then
			unset[#unset + 1] = key
		else
			vim.list_extend(ret, { "--env", ("%s=%s"):format(key, tostring(value)) })
		end
	end
	ret[#ret + 1] = "--"
	if #unset > 0 then
		ret[#ret + 1] = "env"
		for _, key in ipairs(unset) do
			vim.list_extend(ret, { "-u", key })
		end
	end
	vim.list_extend(ret, self.tool.cmd)
end

---@param cmd string[]
---@return table?
function M:spawn(cmd)
	local res = exec_json(cmd, { notify = true })
	local block_id = res and type(res.block_ids) == "table" and res.block_ids[1] or nil
	if not block_id then
		return nil
	end
	self.id = ("rex %s"):format(block_id)
	self.rex_block_id = block_id
	self.started = true
	M._spawned[block_id] = true

	local proc_info = block_process(block_id)
	self.rex_pid = pick_pid(proc_info)

	local session = exec_json({ "rex", "session", "inspect", block_id, "--json" }, { notify = false })
	if session and (session.label or session.session_id) then
		self.mux_session = session.label or session.session_id
	end
	return res
end

---@return sidekick.cli.terminal.Cmd?
function M:start()
	local create = Config.cli.mux.create
	if create == "terminal" then
		create = vim.env.REX_BLOCK and "split" or "window"
		Util.warn({
			'Rex does not support `opts.cli.mux.create = "terminal"`.',
			("Falling back to `%q`."):format(create),
		})
	end

	if create == "window" then
		local cmd = { "rex", "window", "new", self.tool.name, "-c", self.cwd, "--focus=false", "--json" }
		self:add_cmd(cmd)
		self:spawn(cmd)
		if self.started then
			Util.info(("Started **%s** in a new Rex window"):format(self.tool.name))
		end
	else
		local cmd = { "rex", "split", "-c", self.cwd, "--label", self.tool.name, "--focus=false", "--json" }
		if vim.env.REX_BLOCK then
			vim.list_extend(cmd, { "-b", vim.env.REX_BLOCK })
		end
		local vertical = Config.cli.mux.split.vertical
		local dir = vertical and "right" or "below"
		vim.list_extend(cmd, { "--split=" .. dir })
		local size = Config.cli.mux.split.size
		if size and size > 0 and size < 1 then
			local ratio = math.max(1, math.min(99, math.floor(size * 100 + 0.5)))
			vim.list_extend(cmd, { "--ratio", tostring(ratio) })
		end
		self:add_cmd(cmd)
		self:spawn(cmd)
		if self.started then
			Util.info(("Started **%s** in a new Rex split"):format(self.tool.name))
		end
	end
end

---@return boolean
function M:is_placed()
	if not self.rex_block_id then
		return false
	end
	local res = exec_json({ "rex", "block", "inspect", self.rex_block_id, "--json" }, { notify = false })
	return res ~= nil and type(res.block) == "table" and res.block.placement == "placed"
end

function M:focus()
	if not self.rex_block_id then
		return
	end
	Util.exec({ "rex", "focus", self.rex_block_id }, { notify = false })
end

function M:hide()
	if not self.rex_block_id then
		return
	end
	local payload = vim.json.encode({ block_id = self.rex_block_id })
	Util.exec({ "rex", "api", "call", "-s", self.rex_block_id, "session.detach_block", payload }, { notify = false })
end

---@param focus? boolean
function M:show(focus)
	if not self.rex_block_id then
		return
	end
	if not self:is_placed() then
		local anchor_id = vim.env.REX_BLOCK
		if not anchor_id then
			return
		end
		local vertical = Config.cli.mux.split.vertical
		local size = Config.cli.mux.split.size
		local ratio = (size and size > 0 and size < 1) and (1 - size) or 0.5
		local payload = vim.json.encode({
			block_id = self.rex_block_id,
			anchor_block_id = anchor_id,
			direction = vertical and "horizontal" or "vertical",
			side = "after",
			ratio = ratio,
		})
		Util.exec({ "rex", "api", "call", "-s", self.rex_block_id, "session.move_block", payload }, { notify = true })
	end
	if focus ~= false then
		self:focus()
	end
end

---@param opts? { focus?: boolean }
function M:toggle(opts)
	if self:is_placed() then
		self:hide()
	else
		self:show(opts and opts.focus)
	end
end

function M:is_running()
	if self.rex_pid and vim.api.nvim_get_proc(self.rex_pid) ~= nil then
		return true
	end
	if not self.rex_block_id then
		return false
	end
	local info = block_process(self.rex_block_id)
	if not info or (info.last_exit ~= nil and info.last_exit ~= vim.NIL) then
		return false
	end
	self.rex_pid = pick_pid(info)
	return true
end

function M.sessions()
	local sessions_res = exec_json({ "rex", "ls", "--json" }, { notify = false })
	if not sessions_res or type(sessions_res.sessions) ~= "table" then
		return {}
	end

	local ret = {} ---@type sidekick.cli.session.State[]
	local tools = Config.tools()
	local Procs = require("sidekick.cli.procs")
	local procs = Procs.new()

	for _, session in ipairs(sessions_res.sessions) do
		local sid = session.session_id
		if sid then
			local blocks_res = exec_json({ "rex", "block", "ls", "-s", sid, "--json" }, { notify = false })
			for _, block in ipairs(blocks_res and blocks_res.blocks or {}) do
				if block.creator_name == "com.superlogical.terminal" and block.block_id then
					local info = block_process(block.block_id)
					if info and (info.last_exit == nil or info.last_exit == vim.NIL) then
						local candidate_pids = {} ---@type integer[]
						local seen_cand = {} ---@type table<integer, boolean>
						local function add_cand(p)
							if type(p) == "number" and not seen_cand[p] then
								seen_cand[p] = true
								candidate_pids[#candidate_pids + 1] = p
							end
						end

						if type(info.foreground) == "table" then
							add_cand(info.foreground.pid)
						end
						if type(info.ancestors) == "table" then
							for _, anc in ipairs(info.ancestors) do
								if type(anc) == "table" then
									add_cand(anc.pid)
								end
							end
						end
						if type(info.child) == "table" then
							add_cand(info.child.pid)
						end

						local matched = false
						local visited = {} ---@type table<integer, boolean>
						for _, root_pid in ipairs(candidate_pids) do
							if matched then
								break
							end
							procs:walk(root_pid, function(proc)
								if visited[proc.pid] then
									return nil
								end
								visited[proc.pid] = true
								for _, tool in pairs(tools) do
									if tool:is_proc(proc) then
										local pids = Procs.pids(proc.pid)
										for _, cp in ipairs(candidate_pids) do
											if not vim.tbl_contains(pids, cp) then
												pids[#pids + 1] = cp
											end
										end
										ret[#ret + 1] = {
											id = ("rex %s"):format(block.block_id),
											cwd = proc.cwd or pick_cwd(info) or "",
											tool = tool,
											rex_block_id = block.block_id,
											rex_pid = proc.pid,
											mux_session = session.label or sid,
											pids = pids,
										}
										matched = true
										return true
									end
								end
							end)
						end
					end
				end
			end
		end
	end

	return ret
end

---Send text to a Rex terminal block
---@param text string
function M:send(text)
	if not self.rex_block_id then
		return
	end
	local function send()
		Util.exec({ "rex", "send", "-b", self.rex_block_id }, { stdin = text })
	end

	if self.tool.mux_focus then
		-- Send focus-in event first (some TUI apps like qwen ignore input when unfocused)
		Util.exec({ "rex", "send", "-b", self.rex_block_id }, { stdin = "\27[I" })
		vim.defer_fn(send, 50)
	else
		send()
	end
end

---Submit the current input in a Rex terminal block
function M:submit()
	if not self.rex_block_id then
		return
	end
	Util.exec({ "rex", "send-key", "-b", self.rex_block_id, "enter" })
end

---Capture screen and scrollback from a Rex terminal block
---@return string?
function M:dump()
	if not self.rex_block_id then
		return nil
	end
	local lines, ret =
		Util.exec({ "rex", "capture", "-b", self.rex_block_id, "--format=vt", "--trim" }, { notify = false })
	if not lines then
		return nil
	end
	local limit = Config.cli.mux.dump
	if limit and #lines > limit then
		return table.concat(vim.list_slice(lines, #lines - limit + 1), "\n")
	end
	return ret
end

---Patch sidekick.cli toggle/focus/show/hide so they also operate on Rex splits
function M.patch_cli()
	if M._cli_patched then
		return
	end
	M._cli_patched = true

	vim.api.nvim_create_autocmd("VimLeavePre", {
		group = vim.api.nvim_create_augroup("sidekick_rex", { clear = true }),
		callback = function()
			for block_id in pairs(M._spawned) do
				vim.system({ "rex", "block", "close", block_id }):wait()
			end
			M._spawned = {}
		end,
	})

	local Cli = require("sidekick.cli")
	local State = require("sidekick.cli.state")

	local function filter_opts(opts)
		opts = type(opts) == "string" and { name = opts } or opts or {}
		opts.filter = opts.filter or {}
		opts.filter.name = opts.name or opts.filter.name or nil
		return opts
	end

	function Cli.toggle(opts)
		opts = filter_opts(opts)
		State.with(function(state, attached)
			if state.session and state.session.backend == "rex" then
				if attached then
					state.session:show(opts.focus)
				else
					state.session:toggle({ focus = opts.focus })
				end
				return
			end
			if not state.terminal then
				return
			end
			if not attached then
				state.terminal:toggle()
			end
			if state.terminal:is_open() and opts.focus ~= false then
				state.terminal:focus()
			end
		end, {
			attach = true,
			filter = opts.filter,
		})
	end

	function Cli.focus(opts)
		opts = filter_opts(opts)
		State.with(function(state)
			if state.session and state.session.backend == "rex" then
				state.session:show(true)
				return
			end
			if not state.terminal then
				return
			end
			if state.terminal:is_focused() then
				state.terminal:blur()
			else
				state.terminal:focus()
			end
		end, {
			attach = true,
			filter = opts.filter,
			focus = false,
			show = true,
		})
	end

	function Cli.show(opts)
		opts = filter_opts(opts)
		State.with(function(state)
			if state.session and state.session.backend == "rex" then
				state.session:show(opts.focus)
			end
		end, {
			all = opts.all,
			attach = true,
			filter = opts.filter,
			focus = opts.focus,
			show = true,
		})
	end

	function Cli.hide(opts)
		opts = filter_opts(opts)
		State.with(function(state)
			if state.session and state.session.backend == "rex" then
				state.session:hide()
			elseif state.terminal then
				state.terminal:hide()
			end
		end, {
			all = opts.all,
			filter = opts.filter,
		})
	end
end

return M
