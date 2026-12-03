vim.pack.add( {
  { src = "https://github.com/dirichy/vimoi.nvim", },
})

local vimoi_opts = {
  -- chezmoi_source_dir = "~/dotfiles", -- Only if you use a custom source directory
  split = "vertical",
  keymaps = { preview = "<leader>cv" }, -- Disable the default ReAdd mapping
}

require('vimoi').setup(vimoi_opts)


-- switch between live & git-managed file
vim.api.nvim_create_user_command("ChezmoiSwitch", function()
  local current = vim.fn.expand("%:p")

  if current == "" then
    vim.notify("No current file", vim.log.levels.WARN)
    return
  end

  local function chezmoi_path(command, path)
    local result = vim.fn.system({ "chezmoi", command, path })

    if vim.v.shell_error ~= 0 then
      return nil
    end

    return vim.trim(result)
  end

  -- Determine whether we're in the source directory.
  local source_dir = chezmoi_path("source-path", nil)

  if not source_dir then
    vim.notify("Could not find chezmoi source directory",
      vim.log.levels.ERROR)
    return
  end

  source_dir = vim.fn.fnamemodify(source_dir, ":p")
  current = vim.fn.fnamemodify(current, ":p")

  local target

  if current:sub(1, #source_dir) == source_dir then
    -- Source -> destination
    target = chezmoi_path("target-path", current)
  else
    -- Destination -> source
    target = chezmoi_path("source-path", current)
  end

  if not target or target == "" then
    vim.notify("No chezmoi counterpart found",
      vim.log.levels.WARN)
    return
  end

  vim.cmd.edit(vim.fn.fnameescape(target))
end, {
  desc = "Switch between config and chezmoi source",
})

vim.keymap.set("n", "<localleader>cs", "<cmd>ChezmoiSwitch<CR>")


vim.api.nvim_create_user_command("ChezmoiMerge", function()
  local current = vim.fn.expand("%:p")

  if current == "" then
    vim.notify("No current file", vim.log.levels.WARN)
    return
  end

  -- Create a new tab and run chezmoi merge in a terminal.
  vim.cmd.tabnew()
  vim.fn.termopen({
    "chezmoi",
    "merge",
    current,
  })

  vim.cmd.startinsert()
end, {
  desc = "Open chezmoi merge for current file in a new tab",
})

