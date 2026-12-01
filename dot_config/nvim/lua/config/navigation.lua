
-- move lines in visual mode, like VS Code
vim.keymap.set('v', '<A-S-j>', ":m '>+1<CR>gv=gv")
vim.keymap.set('v', '<A-S-k>', ":m '<-2<CR>gv=gv")
-- move back & forth w/ alt keys
vim.keymap.set({'n', 'v'}, '<A-S-h>', "B")
vim.keymap.set({'n', 'v'}, '<A-S-l>', "W")
vim.keymap.set('i', '<M-BS>', '<C-w>')  -- backspace word


-- spider motions, like SubWord navigation
vim.pack.add({
  {src = 'https://github.com/vhyrro/luarocks.nvim', name = "luarocks", opts = {
    rocks = { "luauft8", },
  } },
  {src = 'https://github.com/chrisgrieser/nvim-spider', name = "spider", rocks = "luauft8" },
})

-- require("luarocks").setup()
require("spider").setup()
vim.keymap.set({ "n", "o", "x" }, "<A-h>", "<cmd>lua require('spider').motion('b')<CR>")
-- vim.keymap.set({ "n", "o", "x" }, "<A-h>", "<cmd>lua require('spider').motion('e')<CR>")
vim.keymap.set({ "n", "o", "x" }, "<A-l>", "<cmd>lua require('spider').motion('w')<CR>")
-- vim.keymap.set({ "n", "o", "x" }, "ge", "<cmd>lua require('spider').motion('ge')<CR>")


-- splits & tab resizing
vim.keymap.set("n", "<leader>sE", "<C-w>=", { desc = 'equalize panes' })
vim.keymap.set("n", "<leader>se", function()
  local info = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
  local textwidth = vim.bo.textwidth > 0 and vim.bo.textwidth or 101
  vim.api.nvim_win_set_width(0, textwidth + 1 + info.textoff)
end, { desc = "Set pane width to colorcolumn" })

vim.keymap.set("n", "<leader>sg", function()
  local function contains(node, winid)
    if node[1] == "leaf" then return node[2] == winid end
    for _, child in ipairs(node[2]) do
      if contains(child, winid) then return true end
    end
    return false
  end
  local function first_leaf(node)
    if node[1] == "leaf" then return node[2] end
    return first_leaf(node[2][1])
  end
  local function row_children(node, winid, row)
    if node[1] == "leaf" then
      return node[2] == winid and row or nil
    end
    local next_row = node[1] == "row" and node[2] or row
    for _, child in ipairs(node[2]) do
      local found = row_children(child, winid, next_row)
      if found then return found end
    end
  end

  local cur = vim.api.nvim_get_current_win()
  local function dump_widths(note)
    local lines = { note }
    for _, w in ipairs(vim.fn.getwininfo()) do
      if vim.api.nvim_win_get_config(w.winid).relative == "" then
        local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(w.bufnr), ":t")
        if name == "" then name = "[No Name]" end
        local mark = w.winid == cur and " (current)" or ""
        lines[#lines + 1] = string.format("  #%d %s: %d%s", w.winnr, name, w.width, mark)
      end
    end
    -- -- Debug messages
    -- local msg = table.concat(lines, "\n")
    -- print(msg)
    -- vim.notify(msg)
  end
  local children = row_children(vim.fn.winlayout(), cur)
  if not children then
    dump_widths("sm: no vsplit row (nothing resized)")
    return
  end

  local others = {}
  for _, child in ipairs(children) do
    if not contains(child, cur) then
      local win = first_leaf(child)
      if not vim.wo[win].winfixwidth then
        others[#others + 1] = win
      end
    end
  end

  for _, win in ipairs(others) do
    local info = vim.fn.getwininfo(win)[1]
    local cc = tonumber(tostring(vim.wo[win].colorcolumn):match("%d+")) or 101
    vim.api.nvim_win_set_width(win, cc + info.textoff)
    vim.wo[win].winfixwidth = true
  end
  for _, win in ipairs(others) do
    vim.wo[win].winfixwidth = false
  end
  dump_widths(string.format("sm: resized %d other pane(s)", #others))
end, { desc = "Shrink other panes to colorcolumn width" })

