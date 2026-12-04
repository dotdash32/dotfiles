local config = require("chezmoi-status.config")
local ui = require("chezmoi-status.ui")

local M = {}

---@param opts? table
function M.setup(opts)
  config.setup(opts)

  vim.api.nvim_create_user_command("ChezmoiStatus", function(cmd_opts)
    ui.open(cmd_opts.mods)
  end, {
    desc = "Open fugitive-style chezmoi status buffer",
  })
end

---@param mods? string
function M.open(mods)
  ui.open(mods)
end

function M.refresh()
  ui.refresh()
end

return M
