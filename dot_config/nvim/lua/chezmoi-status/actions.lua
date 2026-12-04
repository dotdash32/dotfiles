local cli = require("chezmoi-status.cli")
local config = require("chezmoi-status.config")

local M = {}

local function notify(msg, level)
  vim.notify("[chezmoi-status] " .. msg, level or vim.log.levels.INFO)
end

---Focus an existing non-status normal window in the current tab, or open one
---to the right so the status sidebar is never clobbered.
---@param status_win? integer
---@return integer
local function ensure_target_window(status_win)
  local wins = vim.api.nvim_tabpage_list_wins(0)
  local alt_win = vim.fn.win_getid(vim.fn.winnr("#"))
  if
    alt_win ~= 0
    and alt_win ~= status_win
    and vim.api.nvim_win_is_valid(alt_win)
    and vim.api.nvim_win_get_config(alt_win).relative == ""
  then
    vim.api.nvim_set_current_win(alt_win)
    return alt_win
  end

  for _, win in ipairs(wins) do
    if win ~= status_win and vim.api.nvim_win_get_config(win).relative == "" then
      vim.api.nvim_set_current_win(win)
      return win
    end
  end

  vim.cmd("rightbelow vsplit")
  return vim.api.nvim_get_current_win()
end

---@param entries ChezmoiStatusEntry[]
---@param limit? integer
---@return string
local function format_entry_list(entries, limit)
  limit = limit or 6
  local lines = {}
  for i = 1, math.min(#entries, limit) do
    lines[#lines + 1] = "  " .. entries[i].path
  end
  if #entries > limit then
    lines[#lines + 1] = ("  ... and %d more"):format(#entries - limit)
  end
  return table.concat(lines, "\n")
end

---@param action "re-add"|"apply"|"forget"
---@param prompt string
---@return boolean
local function confirm(action, prompt)
  if not config.should_confirm(action) then
    return true
  end
  return vim.fn.confirm(prompt, "&Yes\n&No", 2) == 1
end

---@param on_refresh fun()
local function post_mutation_refresh(on_refresh)
  pcall(vim.cmd, "checktime")
  if package.loaded["vimoi.api"] or package.loaded["vimoi"] then
    pcall(function()
      require("vimoi.api").refresh()
    end)
  end
  on_refresh()
end

---@param entry ChezmoiStatusEntry
---@param opts { side?: "source"|"target", cmd?: "edit"|"split"|"tabedit", status_win?: integer }
function M.open_file(entry, opts)
  opts = opts or {}
  local side = opts.side or "source"
  local cmd = opts.cmd or "edit"

  local path
  if side == "target" then
    path = entry.absolute
  else
    path = entry.source_absolute or entry.absolute
    if not entry.source_absolute then
      notify("No source file for " .. entry.path .. "; opening target instead", vim.log.levels.INFO)
    end
  end

  if vim.fn.filereadable(path) ~= 1 and vim.fn.isdirectory(path) ~= 1 then
    notify("File does not exist on disk: " .. path, vim.log.levels.WARN)
    return
  end

  if cmd == "tabedit" then
    vim.cmd("tabedit " .. vim.fn.fnameescape(path))
    return
  end

  ensure_target_window(opts.status_win)
  vim.cmd(cmd .. " " .. vim.fn.fnameescape(path))
end

---@param entry ChezmoiStatusEntry
---@param status_win integer
---@param toggle_inline fun(entry: ChezmoiStatusEntry)
function M.open_diff(entry, status_win, toggle_inline)
  if entry.is_script then
    notify("Scripts have no target file to diff; showing inline diff", vim.log.levels.INFO)
    toggle_inline(entry)
    return
  end

  if not entry.source_absolute then
    notify("No source file for " .. entry.path .. "; showing inline diff", vim.log.levels.INFO)
    toggle_inline(entry)
    return
  end

  if vim.fn.filereadable(entry.absolute) ~= 1 then
    notify("Target file does not exist on disk; showing inline diff", vim.log.levels.INFO)
    toggle_inline(entry)
    return
  end

  ensure_target_window(status_win)

  local diff_mode = config.get().diff
  if diff_mode == "auto" or diff_mode == "vimoi" then
    local ok, vimoi_api = pcall(require, "vimoi.api")
    if ok and vimoi_api and type(vimoi_api.diff_files) == "function" then
      vimoi_api.diff_files(entry.source_absolute, entry.absolute)
      return
    elseif diff_mode == "vimoi" then
      notify("vimoi.nvim is not installed or failed to load", vim.log.levels.ERROR)
      return
    end
  end

  vim.cmd("edit " .. vim.fn.fnameescape(entry.source_absolute))
  vim.cmd("rightbelow vertical diffsplit " .. vim.fn.fnameescape(entry.absolute))
  vim.cmd("wincmd h")
end

---@param entries ChezmoiStatusEntry[]
---@param status_win integer
---@param on_refresh fun()
---@param toggle_inline fun(entry: ChezmoiStatusEntry)
function M.re_add(entries, status_win, on_refresh, toggle_inline)
  if #entries == 0 then
    return
  end

  -- Single-template convenience: offer opening template-aware diff directly.
  if #entries == 1 and entries[1].is_template then
    local entry = entries[1]
    local choice = vim.fn.confirm(
      entry.path .. " is a template (chezmoi re-add skips templates).\nOpen side-by-side diff to merge changes instead?",
      "&Open diff\n&Cancel",
      1
    )
    if choice == 1 then
      M.open_diff(entry, status_win, toggle_inline)
    end
    return
  end

  local eligible = {}
  local skipped_templates = 0
  local skipped_other = 0
  for _, e in ipairs(entries) do
    if e.is_template then
      skipped_templates = skipped_templates + 1
    elseif e.is_script or e.is_deletion or not e.source_absolute or vim.fn.filereadable(e.absolute) ~= 1 then
      skipped_other = skipped_other + 1
    else
      eligible[#eligible + 1] = e
    end
  end

  if #eligible == 0 then
    local reasons = {}
    if skipped_templates > 0 then
      reasons[#reasons + 1] = ("%d template(s)"):format(skipped_templates)
    end
    if skipped_other > 0 then
      reasons[#reasons + 1] = ("%d script/deletion/unapplied entry(ies)"):format(skipped_other)
    end
    notify("Nothing eligible for chezmoi re-add (" .. table.concat(reasons, ", ") .. ")", vim.log.levels.WARN)
    return
  end

  local skip_note = ""
  if skipped_templates > 0 or skipped_other > 0 then
    skip_note = ("\n(Skipping %d template(s), %d script/deletion/unapplied entry(ies))"):format(
      skipped_templates,
      skipped_other
    )
  end

  local prompt
  if #eligible == 1 then
    prompt = ("Re-add %s (destination -> chezmoi source)?%s"):format(eligible[1].path, skip_note)
  else
    prompt = ("Re-add %d file(s) to chezmoi source?\n%s%s"):format(#eligible, format_entry_list(eligible), skip_note)
  end

  if not confirm("re-add", prompt) then
    return
  end

  local targets = {}
  for _, e in ipairs(eligible) do
    targets[#targets + 1] = e.absolute
  end

  cli.re_add(targets, function(ok, msg)
    if not ok then
      notify("re-add failed: " .. tostring(msg), vim.log.levels.ERROR)
      return
    end
    notify(("Re-added %d file(s)"):format(#targets))
    post_mutation_refresh(on_refresh)
  end)
end

---@param entries ChezmoiStatusEntry[]
---@param on_refresh fun()
function M.apply(entries, on_refresh)
  if #entries == 0 then
    return
  end

  local prompt
  if #entries == 1 then
    local e = entries[1]
    if e.is_script then
      prompt = ("Run script %s via chezmoi apply?"):format(e.path)
    elseif e.is_deletion then
      prompt = ("Delete %s via chezmoi apply?"):format(e.absolute)
    else
      prompt = ("Apply %s (overwrite %s)?"):format(e.path, e.absolute)
    end
  else
    prompt = ("Apply %d entry(ies) (overwrite targets / run scripts)?\n%s"):format(#entries, format_entry_list(entries))
  end

  if not confirm("apply", prompt) then
    return
  end

  local targets = {}
  for _, e in ipairs(entries) do
    targets[#targets + 1] = e.absolute
  end

  cli.apply(targets, function(ok, msg)
    if not ok then
      notify("apply failed: " .. tostring(msg), vim.log.levels.ERROR)
      return
    end
    notify(("Applied %d entry(ies)"):format(#targets))
    post_mutation_refresh(on_refresh)
  end)
end

---@param entries ChezmoiStatusEntry[]
---@param on_refresh fun()
function M.forget(entries, on_refresh)
  if #entries == 0 then
    return
  end

  local eligible = {}
  for _, e in ipairs(entries) do
    if e.source_absolute then
      eligible[#eligible + 1] = e
    end
  end

  if #eligible == 0 then
    notify("Selected entry(ies) have no managed source file to forget", vim.log.levels.WARN)
    return
  end

  local prompt
  if #eligible == 1 then
    prompt = ("Forget %s (remove from chezmoi source state)?"):format(eligible[1].path)
  else
    prompt = ("Forget %d entry(ies) from chezmoi source state?\n%s"):format(#eligible, format_entry_list(eligible))
  end

  if not confirm("forget", prompt) then
    return
  end

  local targets = {}
  for _, e in ipairs(eligible) do
    targets[#targets + 1] = e.absolute
  end

  cli.forget(targets, function(ok, msg)
    if not ok then
      notify("forget failed: " .. tostring(msg), vim.log.levels.ERROR)
      return
    end
    notify(("Forgot %d entry(ies)"):format(#targets))
    post_mutation_refresh(on_refresh)
  end)
end

return M
