return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    branch = "v3.x",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-tree/nvim-web-devicons",
      "MunifTanjim/nui.nvim",
      {
        "s1n7ax/nvim-window-picker",
        version = "2.*",
        opts = {
          hint = "floating-big-letter",
        },
      },
    },
    opts = {
      event_handlers = {
        {
          -- git_status defaults to `--untracked-files=all
          -- --ignored=traditional`, which can enumerate every ignored file.
          -- In big repos, like aircam, this is annoying (~2.5M paths, several
          -- seconds, UI blocked). Skip ignored listing; tracked changes are
          -- enough (can also add ignored)
          event = "before_git_status",
          handler = function(args)
            for i, flag in ipairs(args.status_args or {}) do
              if vim.startswith(flag, "--untracked-files=") then
                args.status_args[i] = "--untracked-files=no"
              end
            end
          end,
        },
      },
    },
    keys = {
      { "<C-n>", "<cmd>Neotree filesystem toggle left<cr>" },
      { "<leader>bf", "<cmd>Neotree buffers reveal float<cr>" },
      { "<leader>bs", "<cmd>Neotree git_status toggle float<cr>" },
      { "<leader>bS", "<cmd>Neotree git_status reveal left<cr>" },
      -- { "<leader>bd", "<cmd>Neotree document_symbols toggle left<cr>" },
      { "<leader>be", function()
        vim.cmd("Neotree reveal reveal_force_cwd")
        vim.defer_fn(function() vim.cmd("normal! zz") end, 50)
      end, desc = "Neotree go-to this file" },
    },
  },
  {
    'stevearc/oil.nvim',
    ---@module 'oil'
    ---@type oil.SetupOpts
    opts = {},
    -- Optional dependencies
    -- dependencies = { { "nvim-mini/mini.icons", opts = {} } },
    dependencies = { "nvim-tree/nvim-web-devicons" }, -- use if you prefer nvim-web-devicons
    -- Lazy loading is not recommended because it is very tricky to make it work correctly in all situations.
    lazy = false,
  }
}
