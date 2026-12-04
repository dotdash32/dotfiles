local actions = require("chezmoi-status.actions")
local cli = require("chezmoi-status.cli")
local config = require("chezmoi-status.config")

local M = {}

local ns = vim.api.nvim_create_namespace("chezmoi-status")
local augroup_name = "chezmoi-status-refresh"

local SECTIONS = {
  { key = "changes", title = "Changes" },
  { key = "deletions", title = "Deletions" },
  { key = "scripts", title = "Scripts" },
}

local state = {
  buf = nil,
  data = nil,
  err = nil,
  loading = false,
  request_id = 0,
  line_entries = {}, -- [lnum] = ChezmoiStatusEntry (entry line itself)
  line_owners = {}, -- [lnum] = ChezmoiStatusEntry (entry line OR its inline diff lines)
  line_sections = {}, -- [lnum] = section key
  section_lines = {}, -- ordered list of section header lnums
  entry_lines = {}, -- ordered list of entry lnums
  expanded_diffs = {}, -- [relpath] = string[] | "loading"
}

local function setup_highlights()
  local groups = {
    ChezmoiStatusHeader = { link = "Title", default = true },
    ChezmoiStatusHeaderValue = { link = "Directory", default = true },
    ChezmoiStatusSection = { link = "Statement", default = true },
    ChezmoiStatusCount = { link = "Comment", default = true },
    ChezmoiStatusAdded = { link = "DiffAdd", default = true },
    ChezmoiStatusModified = { link = "DiffChange", default = true },
    ChezmoiStatusDeleted = { link = "DiffDelete", default = true },
    ChezmoiStatusScript = { link = "Special", default = true },
    ChezmoiStatusTemplate = { link = "DiagnosticHint", default = true },
    ChezmoiStatusClean = { link = "DiagnosticOk", default = true },
    ChezmoiStatusError = { link = "ErrorMsg", default = true },
    ChezmoiStatusDiffAdd = { link = "DiffAdd", default = true },
    ChezmoiStatusDiffDelete = { link = "DiffDelete", default = true },
    ChezmoiStatusDiffHunk = { link = "Title", default = true },
    ChezmoiStatusDiffMeta = { link = "Comment", default = true },
  }
  for name, spec in pairs(groups) do
    vim.api.nvim_set_hl(0, name, spec)
  end
end

---@param char string
---@return string?
local function status_char_hl(char)
  if char == "A" then
    return "ChezmoiStatusAdded"
  elseif char == "M" then
    return "ChezmoiStatusModified"
  elseif char == "D" then
    return "ChezmoiStatusDeleted"
  elseif char == "R" then
    return "ChezmoiStatusScript"
  end
end

---@param path string
---@return string
local function shorten_home(path)
  local home = vim.fs.normalize(vim.fn.expand("~"))
  if path == home then
    return "~"
  end
  if vim.startswith(path, home .. "/") then
    return "~" .. path:sub(#home + 1)
  end
  return path
end

---@return integer?
local function find_status_win_in_tab()
  if not state.buf or not vim.api.nvim_buf_is_valid(state.buf) then
    return nil
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(win) == state.buf then
      return win
    end
  end
end

---@return boolean
local function is_status_visible_anywhere()
  if not state.buf or not vim.api.nvim_buf_is_valid(state.buf) then
    return false
  end
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_buf(win) == state.buf then
      return true
    end
  end
  return false
end

local function render()
  if not state.buf or not vim.api.nvim_buf_is_valid(state.buf) then
    return
  end

  local win = find_status_win_in_tab()
  local saved_path = nil
  local saved_line = nil
  if win then
    local cur = vim.api.nvim_win_get_cursor(win)[1]
    saved_line = cur
    local owner = state.line_owners[cur]
    if owner then
      saved_path = owner.path
    end
  end

  local lines = {}
  local marks = {}
  local line_entries = {}
  local line_owners = {}
  local line_sections = {}
  local section_lines = {}
  local entry_lines = {}

  local function add_line(text)
    lines[#lines + 1] = text
    return #lines
  end

  local function add_hl(lnum, col_start, col_end, hl_group)
    marks[#marks + 1] = {
      lnum = lnum,
      col_start = col_start,
      col_end = col_end,
      opts = { hl_group = hl_group },
    }
  end

  local source_label = state.data and shorten_home(state.data.source_dir) or "..."
  local target_label = state.data and shorten_home(state.data.dest_dir) or "~"
  local help_key = config.get().keymaps.help or "g?"

  local l1 = add_line("Source: " .. source_label)
  add_hl(l1, 0, 7, "ChezmoiStatusHeader")
  add_hl(l1, 8, #lines[l1], "ChezmoiStatusHeaderValue")

  local l2 = add_line("Target: " .. target_label)
  add_hl(l2, 0, 7, "ChezmoiStatusHeader")
  add_hl(l2, 8, #lines[l2], "ChezmoiStatusHeaderValue")

  local l3 = add_line("Help:   " .. help_key)
  add_hl(l3, 0, 5, "ChezmoiStatusHeader")
  add_hl(l3, 8, #lines[l3], "Comment")

  add_line("")

  if state.err then
    local le = add_line("Error: " .. state.err)
    add_hl(le, 0, #lines[le], "ChezmoiStatusError")
  elseif state.loading and not state.data then
    local ll = add_line("Loading chezmoi status...")
    add_hl(ll, 0, #lines[ll], "Comment")
  elseif state.data and #state.data.entries == 0 then
    local lc = add_line("Clean — destination matches chezmoi target state.")
    add_hl(lc, 0, #lines[lc], "ChezmoiStatusClean")
  elseif state.data then
    local present_paths = {}
    for _, sec in ipairs(SECTIONS) do
      local list = state.data.sections[sec.key]
      if list and #list > 0 then
        local header_text = ("%s (%d)"):format(sec.title, #list)
        local hl_line = add_line(header_text)
        add_hl(hl_line, 0, #sec.title, "ChezmoiStatusSection")
        add_hl(hl_line, #sec.title + 1, #header_text, "ChezmoiStatusCount")
        line_sections[hl_line] = sec.key
        section_lines[#section_lines + 1] = hl_line

        for _, entry in ipairs(list) do
          present_paths[entry.path] = true
          local eline = add_line(entry.xy .. " " .. entry.path)
          line_entries[eline] = entry
          line_owners[eline] = entry
          entry_lines[#entry_lines + 1] = eline

          local hl_x = status_char_hl(entry.x)
          if hl_x then
            add_hl(eline, 0, 1, hl_x)
          end
          local hl_y = status_char_hl(entry.y)
          if hl_y then
            add_hl(eline, 1, 2, hl_y)
          end

          if entry.is_template then
            marks[#marks + 1] = {
              lnum = eline,
              col_start = 0,
              opts = {
                virt_text = { { "  [tmpl]", "ChezmoiStatusTemplate" } },
                virt_text_pos = "eol",
              },
            }
          end

          local diff_state = state.expanded_diffs[entry.path]
          if diff_state == "loading" then
            local dl = add_line("  Loading diff...")
            line_owners[dl] = entry
            add_hl(dl, 0, #lines[dl], "Comment")
          elseif type(diff_state) == "table" then
            for _, dline in ipairs(diff_state) do
              local text = "  " .. dline
              local dl = add_line(text)
              line_owners[dl] = entry
              local hl
              if vim.startswith(dline, "diff --git") or vim.startswith(dline, "index ")
                or vim.startswith(dline, "--- ") or vim.startswith(dline, "+++ ")
                or vim.startswith(dline, "new file mode") or vim.startswith(dline, "deleted file mode")
              then
                hl = "ChezmoiStatusDiffMeta"
              elseif vim.startswith(dline, "@@") then
                hl = "ChezmoiStatusDiffHunk"
              elseif vim.startswith(dline, "+") then
                hl = "ChezmoiStatusDiffAdd"
              elseif vim.startswith(dline, "-") then
                hl = "ChezmoiStatusDiffDelete"
              end
              if hl then
                add_hl(dl, 0, #text, hl)
              end
            end
          end
        end

        add_line("")
      end
    end

    -- Prune expanded diffs for entries no longer in status.
    for path in pairs(state.expanded_diffs) do
      if not present_paths[path] then
        state.expanded_diffs[path] = nil
      end
    end

    if #lines > 0 and lines[#lines] == "" then
      table.remove(lines)
    end
  end

  state.line_entries = line_entries
  state.line_owners = line_owners
  state.line_sections = line_sections
  state.section_lines = section_lines
  state.entry_lines = entry_lines

  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false

  vim.api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
  for _, m in ipairs(marks) do
    local opts = vim.tbl_extend("force", {}, m.opts)
    if m.col_end then
      opts.end_col = m.col_end
    end
    vim.api.nvim_buf_set_extmark(state.buf, ns, m.lnum - 1, m.col_start, opts)
  end

  if win and vim.api.nvim_win_is_valid(win) then
    local target_line
    if saved_path then
      for _, el in ipairs(entry_lines) do
        if line_entries[el].path == saved_path then
          target_line = el
          break
        end
      end
    end
    if not target_line then
      if saved_line and saved_line >= 1 and saved_line <= #lines then
        target_line = saved_line
      elseif #entry_lines > 0 then
        target_line = entry_lines[1]
      else
        target_line = math.min(1, #lines)
      end
    end
    if target_line and target_line >= 1 and target_line <= #lines then
      vim.api.nvim_win_set_cursor(win, { target_line, 0 })
    end
  end
end

---@param entry ChezmoiStatusEntry
local function expand_entry_diff(entry)
  state.expanded_diffs[entry.path] = "loading"
  render()
  local req_path = entry.path
  cli.fetch_diff(entry.absolute, function(diff_lines, err)
    if state.expanded_diffs[req_path] ~= "loading" then
      return
    end
    if err then
      state.expanded_diffs[req_path] = { "Error: " .. err }
    else
      state.expanded_diffs[req_path] = diff_lines
    end
    render()
  end)
end

---@param entry ChezmoiStatusEntry
local function toggle_entry_diff(entry)
  if state.expanded_diffs[entry.path] then
    state.expanded_diffs[entry.path] = nil
    render()
  else
    expand_entry_diff(entry)
  end
end

local function toggle_diff_at_cursor()
  local lnum = vim.api.nvim_win_get_cursor(0)[1]
  local sec_key = state.line_sections[lnum]
  if sec_key and state.data then
    local list = state.data.sections[sec_key] or {}
    local all_expanded = #list > 0
    for _, entry in ipairs(list) do
      if not state.expanded_diffs[entry.path] then
        all_expanded = false
        break
      end
    end
    if all_expanded then
      for _, entry in ipairs(list) do
        state.expanded_diffs[entry.path] = nil
      end
      render()
    else
      for _, entry in ipairs(list) do
        if not state.expanded_diffs[entry.path] then
          expand_entry_diff(entry)
        end
      end
    end
    return
  end

  local entry = state.line_owners[lnum]
  if entry then
    toggle_entry_diff(entry)
  end
end

---@return ChezmoiStatusEntry?
local function entry_at_cursor()
  local lnum = vim.api.nvim_win_get_cursor(0)[1]
  return state.line_owners[lnum]
end

---@param is_visual boolean
---@return ChezmoiStatusEntry[]
local function entries_for_action(is_visual)
  if not is_visual then
    local entry = entry_at_cursor()
    return entry and { entry } or {}
  end

  local l1 = vim.fn.line("v")
  local l2 = vim.fn.line(".")
  if l1 > l2 then
    l1, l2 = l2, l1
  end
  -- Exit visual mode cleanly before opening prompts.
  local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
  vim.api.nvim_feedkeys(esc, "nx", false)

  local seen = {}
  local selected = {}
  for lnum = l1, l2 do
    local entry = state.line_owners[lnum]
    if entry and not seen[entry.path] then
      seen[entry.path] = true
      selected[#selected + 1] = entry
    end
  end
  return selected
end

---@param list integer[]
---@param direction 1|-1
local function jump_in_list(list, direction)
  if #list == 0 then
    return
  end
  local cur = vim.api.nvim_win_get_cursor(0)[1]
  if direction == 1 then
    for _, lnum in ipairs(list) do
      if lnum > cur then
        vim.api.nvim_win_set_cursor(0, { lnum, 0 })
        return
      end
    end
    vim.api.nvim_win_set_cursor(0, { list[1], 0 })
  else
    for i = #list, 1, -1 do
      if list[i] < cur then
        vim.api.nvim_win_set_cursor(0, { list[i], 0 })
        return
      end
    end
    vim.api.nvim_win_set_cursor(0, { list[#list], 0 })
  end
end

local function show_help()
  local km = config.get().keymaps
  local function k(name)
    return km[name] or "(disabled)"
  end

  local help_lines = {
    " Chezmoi Status Keymaps",
    " ───────────────────────────────────────────────",
    ("  %-12s Open source file in adjacent window"):format(k("open")),
    ("  %-12s Open source file in split / new tab"):format(k("open_split") .. " / " .. k("open_tab")),
    ("  %-12s Open live $HOME target file"):format(k("open_target")),
    ("  %-12s Toggle inline diff (entry or section)"):format(k("toggle_diff")),
    ("  %-12s Side-by-side diff (vimoi / diffsplit)"):format(k("diff") .. " / " .. k("diff_vsplit")),
    ("  %-12s Re-add destination -> source (n/v)"):format(k("re_add")),
    ("  %-12s Apply source -> destination / script (n/v)"):format(k("apply")),
    ("  %-12s Forget from chezmoi source (n/v)"):format(k("forget")),
    ("  %-12s Next / prev entry"):format(k("next_entry") .. " / " .. k("prev_entry")),
    ("  %-12s Next / prev section"):format(k("next_section") .. " / " .. k("prev_section")),
    ("  %-12s Refresh status"):format(k("refresh") .. " / " .. k("refresh_alt")),
    ("  %-12s Close status window"):format(k("close") .. " / " .. k("close_alt")),
    ("  %-12s Toggle this help"):format(k("help")),
  }

  local width = 52
  for _, line in ipairs(help_lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line) + 2)
  end
  local height = #help_lines
  local row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1)
  local col = math.max(0, math.floor((vim.o.columns - width) / 2))

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, help_lines)
  vim.bo[buf].modifiable = false

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " Chezmoi Status ",
    title_pos = "center",
  })

  local function close_help()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  for _, lhs in ipairs({ "q", "<Esc>", km.help }) do
    if lhs and lhs ~= "" then
      vim.keymap.set("n", lhs, close_help, { buffer = buf, nowait = true, silent = true })
    end
  end
end

function M.refresh()
  if not state.buf or not vim.api.nvim_buf_is_valid(state.buf) then
    return
  end

  state.request_id = state.request_id + 1
  local req_id = state.request_id
  state.loading = true
  state.err = nil
  if not state.data then
    render()
  end

  cli.fetch_status(function(data, err)
    if req_id ~= state.request_id then
      return
    end
    state.loading = false
    if err then
      state.err = err
    else
      state.data = data
      state.err = nil
      -- Refresh any currently expanded inline diffs so they stay accurate.
      for path, diff_state in pairs(state.expanded_diffs) do
        if type(diff_state) == "table" then
          for _, entry in ipairs(data.entries) do
            if entry.path == path then
              local target_abs = entry.absolute
              cli.fetch_diff(target_abs, function(lines, derr)
                if state.expanded_diffs[path] then
                  state.expanded_diffs[path] = derr and { "Error: " .. derr } or lines
                  render()
                end
              end)
              break
            end
          end
        end
      end
    end
    render()
  end)
end

---@param buf integer
local function setup_keymaps(buf)
  local km = config.get().keymaps
  local function map(mode, key_name, fn, desc)
    local lhs = km[key_name]
    if not lhs or lhs == "" then
      return
    end
    vim.keymap.set(mode, lhs, fn, { buffer = buf, nowait = true, silent = true, desc = desc })
  end

  local function cur_win()
    return vim.api.nvim_get_current_win()
  end

  map("n", "open", function()
    local e = entry_at_cursor()
    if e then
      actions.open_file(e, { side = "source", cmd = "edit", status_win = cur_win() })
    end
  end, "Open chezmoi source file")

  map("n", "open_split", function()
    local e = entry_at_cursor()
    if e then
      actions.open_file(e, { side = "source", cmd = "split", status_win = cur_win() })
    end
  end, "Open chezmoi source file in split")

  map("n", "open_tab", function()
    local e = entry_at_cursor()
    if e then
      actions.open_file(e, { side = "source", cmd = "tabedit", status_win = cur_win() })
    end
  end, "Open chezmoi source file in new tab")

  map("n", "open_target", function()
    local e = entry_at_cursor()
    if e then
      actions.open_file(e, { side = "target", cmd = "edit", status_win = cur_win() })
    end
  end, "Open live target file")

  map("n", "toggle_diff", toggle_diff_at_cursor, "Toggle inline chezmoi diff")

  local function open_side_diff()
    local e = entry_at_cursor()
    if e then
      actions.open_diff(e, cur_win(), toggle_entry_diff)
    end
  end
  map("n", "diff", open_side_diff, "Open side-by-side chezmoi diff")
  map("n", "diff_vsplit", open_side_diff, "Open side-by-side chezmoi diff")

  map("n", "re_add", function()
    actions.re_add(entries_for_action(false), cur_win(), M.refresh, toggle_entry_diff)
  end, "Re-add entry to chezmoi source")
  map("x", "re_add", function()
    actions.re_add(entries_for_action(true), cur_win(), M.refresh, toggle_entry_diff)
  end, "Re-add selected entries to chezmoi source")

  map("n", "apply", function()
    actions.apply(entries_for_action(false), M.refresh)
  end, "Apply chezmoi entry")
  map("x", "apply", function()
    actions.apply(entries_for_action(true), M.refresh)
  end, "Apply selected chezmoi entries")

  map("n", "forget", function()
    actions.forget(entries_for_action(false), M.refresh)
  end, "Forget chezmoi entry")
  map("x", "forget", function()
    actions.forget(entries_for_action(true), M.refresh)
  end, "Forget selected chezmoi entries")

  map("n", "refresh", M.refresh, "Refresh chezmoi status")
  map("n", "refresh_alt", M.refresh, "Refresh chezmoi status")

  local function close_win()
    local win = vim.api.nvim_get_current_win()
    if #vim.api.nvim_tabpage_list_wins(0) > 1 then
      vim.api.nvim_win_close(win, true)
    else
      vim.cmd("bdelete")
    end
  end
  map("n", "close", close_win, "Close chezmoi status")
  map("n", "close_alt", close_win, "Close chezmoi status")

  map("n", "next_entry", function()
    jump_in_list(state.entry_lines, 1)
  end, "Next chezmoi entry")
  map("n", "prev_entry", function()
    jump_in_list(state.entry_lines, -1)
  end, "Previous chezmoi entry")
  map("n", "next_entry_alt", function()
    jump_in_list(state.entry_lines, 1)
  end, "Next chezmoi entry")
  map("n", "prev_entry_alt", function()
    jump_in_list(state.entry_lines, -1)
  end, "Previous chezmoi entry")

  map("n", "next_section", function()
    jump_in_list(state.section_lines, 1)
  end, "Next chezmoi section")
  map("n", "prev_section", function()
    jump_in_list(state.section_lines, -1)
  end, "Previous chezmoi section")

  map("n", "help", show_help, "Show chezmoi status keymaps")
end

---@param buf integer
local function setup_autocmds(buf)
  local group = vim.api.nvim_create_augroup(augroup_name, { clear = true })

  if config.get().auto_refresh then
    vim.api.nvim_create_autocmd("BufEnter", {
      group = group,
      buffer = buf,
      callback = function()
        if not state.loading then
          M.refresh()
        end
      end,
    })

    vim.api.nvim_create_autocmd("BufWritePost", {
      group = group,
      callback = function(ev)
        if ev.buf ~= state.buf and is_status_visible_anywhere() then
          M.refresh()
        end
      end,
    })
  end

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    buffer = buf,
    callback = function()
      state.buf = nil
      state.data = nil
      state.err = nil
      state.loading = false
      state.expanded_diffs = {}
      state.line_entries = {}
      state.line_owners = {}
      state.line_sections = {}
      state.section_lines = {}
      state.entry_lines = {}
      pcall(vim.api.nvim_del_augroup_by_name, augroup_name)
    end,
  })
end

---@return integer
local function ensure_buffer()
  if state.buf and vim.api.nvim_buf_is_valid(state.buf) then
    return state.buf
  end

  local buf = vim.api.nvim_create_buf(false, true)
  state.buf = buf
  pcall(vim.api.nvim_buf_set_name, buf, "chezmoi://status")
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = false
  vim.bo[buf].buflisted = false
  vim.bo[buf].filetype = "chezmoi-status"

  setup_keymaps(buf)
  setup_autocmds(buf)
  return buf
end

---@param mods? string Command modifiers such as "vertical topleft"
function M.open(mods)
  setup_highlights()

  local existing_win = find_status_win_in_tab()
  if existing_win then
    vim.api.nvim_set_current_win(existing_win)
    M.refresh()
    return
  end

  local buf = ensure_buffer()
  local effective_mods = (mods and mods ~= "") and mods or config.get().window.default_mods

  if effective_mods and effective_mods ~= "" then
    vim.cmd(effective_mods .. " split")
  else
    vim.cmd("split")
  end

  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)

  vim.wo[win].wrap = false
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = "no"
  vim.wo[win].foldcolumn = "0"
  vim.wo[win].cursorline = true

  local width = config.get().window.width
  if width and effective_mods and effective_mods:find("vert") then
    local clamped = math.min(width, math.max(30, math.floor(vim.o.columns * 0.45)))
    vim.api.nvim_win_set_width(win, clamped)
  end

  M.refresh()
end

return M
