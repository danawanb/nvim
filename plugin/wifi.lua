-- Simple Wi‑Fi picker for Neovim using nmcli
-- Lists saved Wi‑Fi connections, lets you filter and connect.
-- Uses Telescope if available; falls back to vim.ui.select.
-- Written by me and claude

local M = {}

local function notify(msg, level)
	local fn = function()
		vim.notify("[wifi] " .. msg, level or vim.log.levels.INFO)
	end
	if vim.in_fast_event and vim.in_fast_event() then
		vim.schedule(fn)
	else
		fn()
	end
end

local function run_list()
	local cmd = { "nmcli", "-t", "-f", "NAME,TYPE", "connection", "show" }
	if vim.system then
		local res = vim.system(cmd, { text = true }):wait()
		if res.code ~= 0 then
			return nil, (res.stderr or "nmcli error")
		end
		local lines = {}
		for s in string.gmatch(res.stdout or "", "([^\n]+)") do
			table.insert(lines, s)
		end
		return lines
	else
		local out = vim.fn.systemlist("nmcli -t -f NAME,TYPE connection show")
		if vim.v.shell_error ~= 0 then
			return nil, table.concat(out, "\n")
		end
		return out
	end
end

local function list_saved_names()
	local lines, err = run_list()
	if not lines then
		notify("Failed: " .. err, vim.log.levels.ERROR)
		return {}
	end
	local names = {}
	for _, l in ipairs(lines) do
		local name, typ = l:match("^(.-):(.+)$")
		if name and typ and (typ == "802-11-wireless" or typ == "wifi") then
			table.insert(names, name)
		end
	end
	return names
end

local function connect(name)
	if not name or name == "" then
		return
	end
	local cmd = { "nmcli", "connection", "up", name }
	if vim.system then
		vim.system(cmd, { text = true }, function(res)
			if res.code == 0 then
				notify('Success "' .. name .. '"')
			else
				notify('Failed "' .. name .. '": ' .. (res.stderr or res.stdout or ""), vim.log.levels.ERROR)
			end
		end)
	else
		local out = vim.fn.system("nmcli connection up " .. vim.fn.shellescape(name))
		if vim.v.shell_error == 0 then
			notify('Success "' .. name .. '"')
		else
			notify('Failed "' .. name .. '": ' .. out, vim.log.levels.ERROR)
		end
	end
end

function M.pick_and_connect(opts)
	opts = opts or {}
	local names = list_saved_names()
	if #names == 0 then
		notify("No saved wifi found", vim.log.levels.WARN)
		return
	end

	local ok = pcall(require, "telescope")
	if ok then
		local pickers = require("telescope.pickers")
		local finders = require("telescope.finders")
		local conf = require("telescope.config").values
		local actions = require("telescope.actions")
		local action_state = require("telescope.actions.state")

		pickers
			.new(opts, {
				prompt_title = "Saved Wi‑Fi ",
				finder = finders.new_table({ results = names }),
				sorter = conf.generic_sorter(opts),
				attach_mappings = function(prompt_bufnr, _)
					actions.select_default:replace(function()
						actions.close(prompt_bufnr)
						local entry = action_state.get_selected_entry()
						local choice = entry and (entry.value or entry[1])
						connect(choice)
					end)
					return true
				end,
			})
			:find()
	else
		vim.ui.select(names, { prompt = "Pilih Wi‑Fi tersimpan" }, function(choice)
			if choice then
				connect(choice)
			end
		end)
	end
end

vim.api.nvim_create_user_command("Wifi", function()
	M.pick_and_connect()
end, { desc = "List saved wifi connect via nmcli" })

return M
