local config = require("chezmoi-status.config")

local M = {}

local cached_source_dir = nil

---@class ChezmoiStatusEntry
---@field x string First status column (last applied vs actual destination)
---@field y string Second status column (actual destination vs target state)
---@field xy string Two-character status code
---@field path string Relative target path
---@field absolute string Absolute target path
---@field source_absolute? string Absolute source path (nil when entry has no source file)
---@field source_relative? string Relative source path (nil when entry has no source file)
---@field is_template boolean
---@field is_script boolean
---@field is_deletion boolean
---@field section "changes"|"deletions"|"scripts"

---@param args string[]
---@param callback fun(res: vim.SystemCompleted)
function M.run(args, callback)
  local exe = config.get().chezmoi_executable
  local cmd = { exe }
  vim.list_extend(cmd, args)
  vim.system(cmd, { text = true }, function(res)
    vim.schedule(function()
      callback(res)
    end)
  end)
end

---@param stdout string
---@return { x: string, y: string, xy: string, path: string }[]
function M.parse_status(stdout)
  local entries = {}
  if not stdout or stdout == "" then
    return entries
  end
  for _, line in ipairs(vim.split(stdout, "\n", { plain = true })) do
    if #line >= 4 then
      local x = line:sub(1, 1)
      local y = line:sub(2, 2)
      local path = line:sub(4)
      if path ~= "" then
        entries[#entries + 1] = {
          x = x,
          y = y,
          xy = x .. y,
          path = path,
        }
      end
    end
  end
  return entries
end

---@param entry { x: string, y: string }
---@return "changes"|"deletions"|"scripts"
function M.classify(entry)
  if entry.y == "R" then
    return "scripts"
  end
  if entry.y == "D" then
    return "deletions"
  end
  return "changes"
end

---@param callback fun(data?: table, err?: string)
function M.fetch_status(callback)
  local exe = config.get().chezmoi_executable
  if vim.fn.executable(exe) ~= 1 then
    callback(nil, ("chezmoi executable not found: %s"):format(exe))
    return
  end

  local pending = cached_source_dir and 2 or 3
  local status_res, managed_res, source_res

  local function on_done()
    pending = pending - 1
    if pending > 0 then
      return
    end

    if status_res.code ~= 0 then
      local msg = vim.trim(status_res.stderr or "")
      callback(nil, msg ~= "" and msg or ("chezmoi status exited with code " .. tostring(status_res.code)))
      return
    end

    if source_res and source_res.code == 0 then
      local dir = vim.trim(source_res.stdout or "")
      if dir ~= "" then
        cached_source_dir = dir
      end
    end

    local managed = {}
    if managed_res and managed_res.code == 0 and managed_res.stdout and managed_res.stdout ~= "" then
      local ok, decoded = pcall(vim.json.decode, managed_res.stdout)
      if ok and type(decoded) == "table" then
        managed = decoded
      end
    end

    local dest_dir = vim.fs.normalize(vim.fn.expand("~"))
    local raw_entries = M.parse_status(status_res.stdout or "")
    local entries = {}
    local sections = {
      changes = {},
      deletions = {},
      scripts = {},
    }

    for _, raw in ipairs(raw_entries) do
      local meta = managed[raw.path]
      local has_source = meta and type(meta.sourceRelative) == "string" and meta.sourceRelative ~= ""
      local source_relative = has_source and meta.sourceRelative or nil
      local source_absolute = has_source and meta.sourceAbsolute or nil
      local absolute = (meta and meta.absolute) or (dest_dir .. "/" .. raw.path)
      local section = M.classify(raw)

      ---@type ChezmoiStatusEntry
      local entry = {
        x = raw.x,
        y = raw.y,
        xy = raw.xy,
        path = raw.path,
        absolute = absolute,
        source_absolute = source_absolute,
        source_relative = source_relative,
        is_template = source_relative ~= nil and source_relative:match("%.tmpl$") ~= nil,
        is_script = raw.y == "R",
        is_deletion = raw.y == "D",
        section = section,
      }
      entries[#entries + 1] = entry
      sections[section][#sections[section] + 1] = entry
    end

    callback({
      source_dir = cached_source_dir or vim.fs.normalize(vim.fn.expand("~/.local/share/chezmoi")),
      dest_dir = dest_dir,
      entries = entries,
      sections = sections,
    })
  end

  M.run({ "status", "--path-style=relative" }, function(res)
    status_res = res
    on_done()
  end)

  M.run({ "managed", "--include=all", "--path-style=all", "--format=json" }, function(res)
    managed_res = res
    on_done()
  end)

  if not cached_source_dir then
    M.run({ "source-path" }, function(res)
      source_res = res
      on_done()
    end)
  end
end

---@param abs_target string
---@param callback fun(lines?: string[], err?: string)
function M.fetch_diff(abs_target, callback)
  M.run({ "diff", "--use-builtin-diff", "--no-pager", "--color=false", "--", abs_target }, function(res)
    if res.code ~= 0 then
      local msg = vim.trim(res.stderr or "")
      callback(nil, msg ~= "" and msg or ("chezmoi diff exited with code " .. tostring(res.code)))
      return
    end
    local stdout = res.stdout or ""
    if stdout == "" then
      callback({ "(no textual diff)" })
      return
    end
    local lines = vim.split(stdout, "\n", { plain = true })
    if #lines > 0 and lines[#lines] == "" then
      table.remove(lines)
    end
    callback(lines)
  end)
end

---@param subcmd string[]
---@param targets string[]
---@param callback fun(ok: boolean, message?: string)
local function run_mutation(subcmd, targets, callback)
  local args = {}
  vim.list_extend(args, subcmd)
  args[#args + 1] = "--"
  vim.list_extend(args, targets)
  M.run(args, function(res)
    if res.code ~= 0 then
      local err = vim.trim(res.stderr or "")
      if err == "" then
        err = vim.trim(res.stdout or "")
      end
      callback(false, err ~= "" and err or ("chezmoi exited with code " .. tostring(res.code)))
      return
    end
    callback(true, vim.trim(res.stdout or ""))
  end)
end

---@param abs_targets string[]
---@param callback fun(ok: boolean, message?: string)
function M.re_add(abs_targets, callback)
  run_mutation({ "re-add" }, abs_targets, callback)
end

---@param abs_targets string[]
---@param callback fun(ok: boolean, message?: string)
function M.apply(abs_targets, callback)
  run_mutation({ "apply", "--force", "--no-tty" }, abs_targets, callback)
end

---@param abs_targets string[]
---@param callback fun(ok: boolean, message?: string)
function M.forget(abs_targets, callback)
  run_mutation({ "forget", "--force", "--no-tty" }, abs_targets, callback)
end

return M
