return {
  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    config = function()
      require("nvim-treesitter").setup()
      vim.api.nvim_create_autocmd("FileType", {
        callback = function()
          pcall(vim.treesitter.start)
        end,
      })
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter-textobjects",
    branch = "main", -- supposedly, the api changed :/
    config = function()
      -- Comment text object: `ic`/`ac` select the comment node, so `gwic`
      -- reflows just the comment without touching adjacent code.
      local select = require("nvim-treesitter-textobjects.select")
      vim.keymap.set({ "x", "o" }, "ic", function()
        select.select_textobject("@comment.outer", "textobjects")
      end, { desc = "Comment (treesitter)" })
      vim.keymap.set({ "x", "o" }, "ac", function()
        select.select_textobject("@comment.outer", "textobjects")
      end, { desc = "Comment (treesitter)" })
    end, -- config function
  },
}
