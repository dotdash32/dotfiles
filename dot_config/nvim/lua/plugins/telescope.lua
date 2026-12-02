return {
  {
    'nvim-telescope/telescope.nvim', version = '*',
    dependencies = {
      'nvim-lua/plenary.nvim',
      { 'nvim-telescope/telescope-fzf-native.nvim', build = 'make' },
    },
    config = function()
      local sym_width = 35
      require('telescope').setup {
        pickers = {
          lsp_document_symbols =          { symbol_width = sym_width, show_line = true },
          lsp_workspace_symbols =         { symbol_width = sym_width, show_line = true },
          lsp_dynamic_workspace_symbols = { symbol_width = sym_width, show_line = true },
          treesitter =                    { symbol_width = sym_width, show_line = true },
        },
      }
      local builtin = require('telescope.builtin')
      vim.keymap.set('n', '<leader>ff', builtin.find_files, { desc = 'Telescope find files' })
      vim.keymap.set('n', "<C-p>",      builtin.find_files, {})
      vim.keymap.set('n', '<leader>fg', builtin.live_grep, { desc = 'Telescope live grep' })
      vim.keymap.set('n', '<leader>lg', builtin.live_grep, { desc = 'Telescope live grep' })
      vim.keymap.set('n', '<leader>fG', function()
        builtin.live_grep({ default_text = vim.fn.expand('<cword>') })
      end, { desc = 'Telescope live grep word under cursor' })
      vim.keymap.set('n', '<leader>fb',
        function()
          builtin.buffers( { sort_mru = true, ignore_current_buffer = false } )
        end, { desc = 'Telescope buffers' })
      vim.keymap.set('n', '<leader>fm', builtin.marks, { desc = 'Telescope marks' })
      vim.keymap.set('n', '<leader>fd', builtin.lsp_document_symbols,
        { desc = 'Telescope LSP document symbols' })
      vim.keymap.set('n', '<leader>fD', builtin.lsp_workspace_symbols,
        { desc = 'Telescope LSP workspace symbols' })
      vim.keymap.set('n', '<leader>ft', builtin.treesitter, { desc = 'Telescope treesitter' })
      vim.keymap.set('n', '<leader>fs', builtin.git_status, { desc = 'Telescope git status' })
      -- vim.keymap.set('n', '<leader>fh', builtin.help_tags, { desc = 'Telescope help tags' })
      vim.keymap.set("n", "<leader><leader>", builtin.oldfiles, {})

    end,
  },
  {
    "jmacadie/telescope-hierarchy.nvim",
    dependencies = {
      {
        "nvim-telescope/telescope.nvim",
        dependencies = { "nvim-lua/plenary.nvim" },
      },
    },
    keys = {
      { -- lazy style key map
        "<leader>li",
        "<cmd>Telescope hierarchy incoming_calls<cr>",
        desc = "LSP: [S]earch [I]ncoming Calls",
      },
      {
        "<leader>lo",
        "<cmd>Telescope hierarchy outgoing_calls<cr>",
        desc = "LSP: [S]earch [O]utgoing Calls",
      },
    },
  },
}
