vim.pack.add( {
  { src = "https://github.com/dirichy/vimoi.nvim", },
  { src = "git@github-dotdash:dotdash32/chezmoi-status.nvim.git", }  -- private 
})

local vimoi_opts = {
  -- chezmoi_source_dir = "~/dotfiles", -- Only if you use a custom source directory
  split = "vertical",
  keymaps = { 
    preview = "<leader>cv", -- Disable the default ReAdd mapping
    toggle  = "<leader>ct", 
    diff    = "<leader>cd", 
  }, 
}

require('vimoi').setup(vimoi_opts)

require("chezmoi-status").setup({
  confirm = "all",
})

vim.keymap.set("n", "<leader>cs", "<cmd>vertical topleft ChezmoiStatus<cr>", {
  desc = "Chezmoi status",
})

