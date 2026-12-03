vim.pack.add({
  -- trailing whitespace highlight & cleanup
  { src = 'https://github.com/nvim-mini/mini.trailspace', version = 'stable' },
  { src = 'https://github.com/nvim-mini/mini.ai', version = 'stable' },
  { src = 'https://github.com/nvim-mini/mini.hipatterns', version = 'stable' },
  { src = 'https://github.com/nvim-mini/mini.icons', version = 'stable' },
  { src = 'https://github.com/junegunn/vim-easy-align', },
  { src = 'https://github.com/Aasim-A/scrollEOF.nvim', },
  { src = "https://github.com/nvim-mini/mini.pairs", version = 'stable' },
})

require('mini.trailspace').setup()

require('mini.ai').setup()

require('mini.pairs').setup({
 mappings = {
    ['"'] = false, -- Disables double quote pairing
    ["'"] = false, -- Disables single quote pairing
    ['`'] = false, -- Disables backtick pairing
  },
})

local hipatterns = require('mini.hipatterns')
hipatterns.setup({
  highlighters = {
    hex_color = hipatterns.gen_highlighter.hex_color(),
  },
})

-- easy align
vim.keymap.set("x", "ga", "<Plug>(EasyAlign)", {
    remap = true,
    desc = "Align selected text",
})

require('scrollEOF').setup({
  insert_mode = true,
})
