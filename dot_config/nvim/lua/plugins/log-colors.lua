return {
  {
    "m00qek/baleia.nvim",
    event = "VeryLazy",
    config = function()
      vim.g.baleia = require("baleia").setup({})

      -- Colorize a buffer: convert literal "#033" escapes into real ESC
      -- bytes (0x1b) so baleia can parse the embedded ANSI color codes.
      -- Buffers that already contain real ESC bytes work too (gsub no-ops).
      local function colorize(buf)
        buf = buf or vim.api.nvim_get_current_buf()
        local esc = string.char(27) -- real ESC byte (0x1b)
        local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
        for i, l in ipairs(lines) do
          lines[i] = l:gsub("#033", esc)
        end
        vim.bo[buf].modifiable = true
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        -- baleia strips the ANSI escapes from the buffer text, so it needs
        -- the buffer to stay modifiable. Mark it 'readonly' (requires :w!)
        -- instead so the real-ESC bytes aren't accidentally saved back.
        vim.g.baleia.once(buf)
        vim.bo[buf].modified = false
        vim.bo[buf].readonly = true
      end

      vim.api.nvim_create_user_command("LogColorize", function()
        colorize()
      end, { desc = "Colorize ANSI escapes in the current buffer" })

      vim.api.nvim_create_autocmd("BufReadPost", {
        pattern = { "*.log", "*syslog*", "system.log", "*.runlog" },
        callback = function(args)
          colorize(args.buf)
        end,
      })
    end,
  },
}
