vim.pack.add( {
  { src = "https://github.com/vimwiki/vimwiki" },
  { src = "https://github.com/MeanderingProgrammer/render-markdown.nvim", },
  { src = "https://github.com/lukevanlukevan/frankly.nvim", },
})

-- set as markdown
vim.g.vimwiki_syntax = 'markdown'
vim.g.vimwiki_ext = 'md'
vim.g.vimwiki_path = '~/Nextcloud/Notes/'  -- might need to symlink
-- vim.g.vimwiki_path = '~/vimwiki/'

-- setup markdown formatting
vim.api.nvim_set_hl(0, "RenderMarkdownChecked", {
    link = "DiagnosticOk",
})
require('render-markdown').setup({
  completions = { lsp = { enabled = true } },
  file_types = { 'markdown', 'vimwiki' },
  checkbox = {
    unchecked = { icon = "☐ ", },
    checked = {
      icon = "✔ ",
      highlight = "DiagnosticOk",
      scope_highlight = '@markup.strikethrough',
    },
    custom = {
        todo = {
            raw = "[-]",
            rendered = "⏳",
            highlight = "DiagnosticWarn",
        },
        overdue = {
          raw = "[o]",
          rendered = "⚠",
          highlight = "DiagnosticError",
        },
      },
    },
    code = {
      width = 'block',
      min_width = '80'
    },
})

vim.treesitter.language.register('markdown', 'vimwiki')

-- extra commands
-- add date
vim.keymap.set("n", "<leader>id", function()
  vim.api.nvim_put({ vim.fn.strftime("%Y-%m-%d") }, "c", true, true)
end, { desc = "Insert current date" })

-- setup frankly, pop up todos
require('frankly').setup( {
  target_dir = "~/Nextcloud/Notes/daily-todos/",
  border = "single",   -- single, rounded, etc.
  position = "center", -- topleft, topright, bottomleft, bottomright
  opts = { -- TODO(josh.d): this doesn't work yet....
    width = 0.8,         -- width of window in % of screen size
    height = 80,        -- height of window in % of screen size
  },
})

