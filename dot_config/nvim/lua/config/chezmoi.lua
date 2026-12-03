vim.pack.add( {
  { src = "https://github.com/dirichy/vimoi.nvim", },
})

local vimoi_opts = {
  -- chezmoi_source_dir = "~/dotfiles", -- Only if you use a custom source directory
  split = "vertical",
  keymaps = { preview = "<leader>cv" }, -- Disable the default ReAdd mapping
}

require('vimoi').setup(vimoi_opts)

