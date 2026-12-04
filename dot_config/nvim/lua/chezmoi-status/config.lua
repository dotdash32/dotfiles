local M = {}

M.defaults = {
  chezmoi_executable = "chezmoi",
  confirm = "all", -- "all" | "destructive" | false
  diff = "auto", -- "auto" | "vimoi" | "native"
  window = {
    default_mods = "vertical topleft",
    width = 50,
  },
  auto_refresh = true,
  keymaps = {
    open = "<CR>",
    open_split = "o",
    open_tab = "O",
    open_target = "gt",
    toggle_diff = "=",
    diff = "dd",
    diff_vsplit = "dv",
    re_add = "s",
    apply = "A",
    forget = "X",
    refresh = "r",
    refresh_alt = "R",
    close = "q",
    close_alt = "gq",
    next_entry = "]f",
    prev_entry = "[f",
    next_entry_alt = "<C-n>",
    prev_entry_alt = "<C-p>",
    next_section = "]]",
    prev_section = "[[",
    help = "g?",
  },
}

M.options = vim.deepcopy(M.defaults)

---@param opts? table
---@return table
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
  return M.options
end

---@return table
function M.get()
  return M.options
end

---@param action "re-add"|"apply"|"forget"
---@return boolean
function M.should_confirm(action)
  local mode = M.options.confirm
  if mode == "all" or mode == true then
    return true
  end
  if mode == "destructive" then
    return action ~= "re-add"
  end
  return false
end

return M
