-- Filetype detection
vim.filetype.add({
  extension = {
    md = "markdown",
    cc = "cpp",
    lcm = "cpp",
    bzl = "bzl",
  },
  pattern = {
    [".*BUILD"] = "bzl",
    [".*BUILD%.bazel"] = "bzl",
    [".*WORKSPACE"] = "bzl",
  },
})

-- General options
vim.opt.swapfile = false
vim.opt.number = true
vim.opt.expandtab = true
vim.opt.smarttab = true
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4
vim.opt.tabstop = 4
vim.opt.colorcolumn = "101"
vim.opt.autoindent = true
vim.opt.smartindent = false
vim.opt.cindent = false
vim.opt.visualbell = false

-- Filetype-specific indentation
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "cpp", "tex", "lcm", "proto", "djinni", "lua" },
  callback = function()
    vim.opt_local.shiftwidth = 2
    vim.opt_local.softtabstop = 2
    vim.opt_local.tabstop = 2
  end,
})

-- set format options on file load
vim.api.nvim_create_autocmd("FileType", {
  callback = function()
    -- vim.opt.formatoptions:remove("t") -- maybe no auto-wrap
    vim.opt.formatoptions:remove("o")
  end,
})

-- Hard wrap width for programming files
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "c", "cpp", "java", "python" },
  callback = function()
    vim.opt_local.textwidth = 100
  end,
})

-- format the current file, not universal 
-- vim.keymap.set('n', '<leader>cf', "<cmd> !code_format % <CR>")
