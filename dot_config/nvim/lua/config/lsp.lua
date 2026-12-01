vim.pack.add{
    { src = 'https://github.com/neovim/nvim-lspconfig' },
    { src = 'https://github.com/mason-org/mason.nvim' },
    -- { src = 'https://github.com/mason-org/mason-lspconfig.nvim' }, -- doesn't do much now
}

require('mason').setup()

-- Prefer aircam's pinned clangd (matches llvm_tools clang-format 21).
-- Off-machine, Mason's clangd is on Neovim's PATH after mason.setup().
local function first_executable(paths)
  for _, path in ipairs(paths) do
    if vim.fn.executable(path) == 1 then
      return path
    end
  end
end

local clangd = first_executable({
  '/home/skydio/aircam/external/llvm_tools/bin/clangd',
  vim.fn.stdpath('data') .. '/mason/bin/clangd',
}) or 'clangd'

-- One clangd per workspace when lspmux is installed. Direct clangd otherwise.
local lspmux = first_executable({
  'lspmux',
  vim.fn.expand('~/.cargo/bin/lspmux'),
})

local clangd_cmd = { clangd, '--background-index' }
if lspmux then
  clangd_cmd = {
    lspmux, 'client', '--server-path', clangd, '--', '--background-index',
  }
end

vim.lsp.config('clangd', {
  cmd = clangd_cmd,
  root_markers = { '.clangd', 'compile_commands.json', 'WORKSPACE' },
})

vim.lsp.config('lua_ls', {
    settings = {
        Lua = {
            runtime = { version = 'LuaJIT' },
            workspace = {
                library = vim.api.nvim_get_runtime_file('', true),
                checkThirdParty = false,
            },
        },
    },
})

vim.lsp.config('pyright', {})

-- bazel like
vim.lsp.config('starpls', {})

vim.lsp.enable({ 'clangd', 'lua_ls', 'pyright', 'starpls' })

vim.keymap.set('n', '<leader>ld', vim.diagnostic.open_float)
vim.keymap.set("n", "<leader>ho", "<cmd>LspClangdSwitchSourceHeader<cr>")
vim.keymap.set('n', 'grd',        vim.lsp.buf.definition)
vim.keymap.set('n', 'grD',        vim.lsp.buf.declaration)
vim.keymap.set('n', '<leader>lr', function()
  vim.lsp.semantic_tokens.force_refresh(0)
end, { desc = "reload semantic tokens" })

-- Nudge the shared clangd to re-read compile_commands.json after regenerating it.
-- No file watcher is registered (didChangeWatchedFiles.dynamicRegistration = false),
-- so clangd won't pick up CDB changes on its own.
vim.api.nvim_create_user_command('ClangdReloadCDB', function()
  for _, client in ipairs(vim.lsp.get_clients({ name = 'clangd' })) do
    client:notify('workspace/didChangeWatchedFiles', {
      changes = {
        { uri = vim.uri_from_fname(client.root_dir .. '/compile_commands.json'), type = 2 },
      },
    })
  end
  -- Re-open the current buffer (re-sends didOpen) as a belt-and-suspenders
  -- re-resolve, but never clobber unsaved changes.
  if not vim.bo.modified then
    vim.cmd('edit')
  end
end, { desc = "clangd: re-read compile_commands.json for current buffer" })

vim.api.nvim_create_autocmd('LspAttach', {
    callback = function(ev)
        local client = assert(vim.lsp.get_client_by_id(ev.data.client_id))
        -- clangd only understands file:// URIs; detach from fugitive://, oil://, etc.
        if client.name == 'clangd'
           and not vim.uri_from_bufnr(ev.buf):match('^file://') then
            vim.schedule(function()
                vim.lsp.buf_detach_client(ev.buf, client.id)
            end)
            return
        end
        if client:supports_method('textDocument/completion') then
            vim.lsp.completion.enable(true, client.id, ev.buf, {autotrigger = true})
        end
    end,
})

vim.opt.completeopt = { 'menuone', 'noselect' }

vim.o.pumheight = 5
vim.o.pumborder = 'rounded'
