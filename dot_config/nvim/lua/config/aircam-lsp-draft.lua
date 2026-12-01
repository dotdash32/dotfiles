
  -- aircam LSP / format / lint — single-file perusal copy
  -- Requires Neovim 0.12 (vim.pack + vim.lsp.config / vim.lsp.enable).
  -- Run ./skybuild once so host bins and the Python venv exist.
  -- Open the real path (/home/skydio/aircam2), not a symlink.
  ---------------------------------------------------------------------------
  -- Pack
  ---------------------------------------------------------------------------
  vim.api.nvim_create_autocmd('PackChanged', {
    callback = function(ev)
      local name, kind = ev.data.spec.name, ev.data.kind
      if name == 'nvim-treesitter' and (kind == 'install' or kind == 'update') then
        if not ev.data.active then
          vim.cmd.packadd('nvim-treesitter')
        end
        vim.cmd('TSUpdate')
      end
    end,
  })
  vim.pack.add({
    'https://github.com/neovim/nvim-lspconfig',
    { src = 'https://github.com/nvim-treesitter/nvim-treesitter', version = 'main' },
    'https://github.com/stevearc/conform.nvim',
    'https://github.com/mfussenegger/nvim-lint',
  })
  ---------------------------------------------------------------------------
  -- Aircam helpers
  ---------------------------------------------------------------------------
  local aircam = {}
  function aircam.root(buf)
    return vim.fs.root(buf or 0, {
      'skyrun',
      'compile_commands.json',
      '.vscode/aircam.code-workspace',
    })
  end
  local function host_tools(root)
    return root .. '/build/tools.runfiles/aircam/build/host_aircam/bin'
  end
  function aircam.host_bin(name)
    local root = aircam.root()
    if not root then
      return name
    end
    local path = host_tools(root) .. '/' .. name
    return vim.uv.fs_stat(path) and path or name
  end
  function aircam.bin_or(rel, fallback)
    local root = aircam.root()
    if not root then
      return fallback
    end
    local path = root .. '/' .. rel
    return vim.uv.fs_stat(path) and path or fallback
  end
  function aircam.python()
    return aircam.bin_or('build/python3_venv/bin/python', 'python3')
  end
  local root = aircam.root()
  ---------------------------------------------------------------------------
  -- Shared editor bits
  ---------------------------------------------------------------------------
  vim.o.textwidth = 100
  vim.opt.colorcolumn = '100'
  require('nvim-treesitter').setup({
    ensure_install = {
      'c',
      'cpp',
      'cuda',
      'python',
      'typescript',
      'tsx',
      'javascript',
      'go',
      'rust',
      'starlark',
      'proto',
      'graphql',
      'yaml',
      'bash',
      'json',
      'jsonnet',
      'hcl',
      'lua',
    },
  })
  vim.api.nvim_create_autocmd('LspAttach', {
    callback = function(ev)
      local opts = { buffer = ev.buf }
      vim.keymap.set('n', 'gd', vim.lsp.buf.definition, opts)
      vim.keymap.set('n', 'gr', vim.lsp.buf.references, opts)
      vim.keymap.set('n', 'K', vim.lsp.buf.hover, opts)
      vim.keymap.set('n', '<leader>rn', vim.lsp.buf.rename, opts)
      -- Pyright must not format or organize imports; ruff owns those.
      local client = vim.lsp.get_client_by_id(ev.data.client_id)
      if client and client.name == 'pyright' then
        client.server_capabilities.documentFormattingProvider = false
        client.server_capabilities.documentRangeFormattingProvider = false
      end
    end,
  })
  ---------------------------------------------------------------------------
  -- Conform: format-on-save hub
  -- LSP-capable languages use lsp_format fallback (clangd/ruff/gopls/rust-analyzer).
  -- Prettier, buildifier, and clang-format-on-proto/slang are not LSPs.
  ---------------------------------------------------------------------------
  require('conform').setup({
    format_on_save = {
      timeout_ms = 3000,
      lsp_format = 'fallback',
    },
    formatters_by_ft = {
      javascript = { 'prettier' },
      javascriptreact = { 'prettier' },
      typescript = { 'prettier' },
      typescriptreact = { 'prettier' },
      json = { 'prettier' },
      jsonc = { 'prettier' },
      bzl = { 'buildifier' },
      proto = { 'clang_format' },
      slang = { 'clang_format' },
    },
    formatters = {
      prettier = {
        command = function()
          return aircam.bin_or('node_modules/.bin/prettier', 'prettier')
        end,
        cwd = function()
          return aircam.root()
        end,
      },
      buildifier = {
        command = function()
          return aircam.host_bin('buildifier_runner')
        end,
        args = { '-lint=fix', '-mode=fix', '$FILENAME' },
      },
      clang_format = {
        prepend_args = { '--style=file' },
      },
    },
  })
  local lint = require('lint')
  ---------------------------------------------------------------------------
  -- C / C++ / CUDA
  ---------------------------------------------------------------------------
  vim.filetype.add({
    extension = { cu = 'cpp', cuh = 'cpp', tcc = 'cpp' },
  })
  vim.lsp.config('clangd', {
    cmd = {
      aircam.host_bin('clangd'), -- Bazel-pinned 21.1.8, not system clangd
      '--background-index',
      '--header-insertion=iwyu',
      -- '--query-driver=**', -- uncomment if bazel compiler wrappers hide sysheaders
    },
    root_markers = { 'compile_commands.json', 'skyrun' },
  })
  ---------------------------------------------------------------------------
  -- Python  (pyright = analysis, ruff = format/lint, mypy = types)
  ---------------------------------------------------------------------------
  vim.lsp.config('pyright', {
    settings = {
      python = {
        pythonPath = aircam.python(),
        analysis = {
          autoSearchPaths = false,
          typeCheckingMode = 'off',
        },
      },
    },
  })
  vim.lsp.config('ruff', {
    cmd = { aircam.host_bin('ruff'), 'server' },
    init_options = {
      settings = {
        organizeImports = true,
      },
    },
  })
  lint.linters.mypy.cmd = (root and (root .. '/build/python3_venv/bin/mypy')) or 'mypy'
  lint.linters_by_ft.python = { 'mypy' }
  ---------------------------------------------------------------------------
  -- TypeScript / JavaScript
  -- typescript is a shim; real tsserver is @typescript/old. Do not use tsgo.
  ---------------------------------------------------------------------------
  local tsdk = root and (root .. '/node_modules/@typescript/old/lib') or nil
  local ts_ls = root and (root .. '/node_modules/.bin/typescript-language-server')
  vim.lsp.config('ts_ls', {
    cmd = ts_ls and {
      'node',
      '--max-old-space-size=8192',
      ts_ls,
      '--stdio',
    } or nil,
    init_options = tsdk and {
      tsserver = { path = tsdk .. '/tsserver.js' },
    } or nil,
  })
  vim.lsp.config('eslint', {
    settings = { workingDirectories = { mode = 'auto' } },
  })
  vim.api.nvim_create_autocmd('BufWritePre', {
    pattern = { '*.ts', '*.tsx', '*.js', '*.jsx' },
    callback = function(ev)
      vim.lsp.buf.code_action({
        context = { only = { 'source.fixAll.eslint' }, diagnostics = {} },
        apply = true,
        bufnr = ev.buf,
      })
    end,
  })
  ---------------------------------------------------------------------------
  -- Go  (native gopls, no GOPACKAGESDRIVER)
  ---------------------------------------------------------------------------
  local goroot = root and (root .. '/external/go_sdk') or nil
  vim.lsp.config('gopls', {
    cmd_env = goroot and {
      GOROOT = goroot,
      PATH = goroot .. '/bin:' .. vim.env.PATH,
    } or nil,
    settings = {
      gopls = {
        gofumpt = true,
        ['local'] = 'skyd.io/aircam',
        directoryFilters = {
          '-**',
          '+cloud/go',
          '+cloud/onprem',
          '+cloud/services',
          '+tools/gazelle',
          '+cloud/temporal/go',
          '+pbtypes',
          '+channels',
        },
        semanticTokens = true,
        usePlaceholders = true,
      },
    },
  })
  ---------------------------------------------------------------------------
  -- Rust  (Bazel rustfmt / rust_check, not cargo)
  -- $saved_file is VS Code-only; rust-analyzer does not expand it.
  ---------------------------------------------------------------------------
  vim.lsp.config('rust_analyzer', {
    settings = {
      ['rust-analyzer'] = {
        rustfmt = {
          overrideCommand = { aircam.host_bin('rustfmt'), '--' },
        },
        check = {
          overrideCommand = { aircam.host_bin('rust_check') },
        },
      },
    },
  })
  ---------------------------------------------------------------------------
  -- Starlark / Bazel
  ---------------------------------------------------------------------------
  vim.filetype.add({
    extension = { bzl = 'bzl', bazel = 'bzl', sky = 'bzl' },
    filename = {
      WORKSPACE = 'bzl',
      BUILD = 'bzl',
      ['BUILD.bazel'] = 'bzl',
    },
  })
  ---------------------------------------------------------------------------
  -- GraphQL / HCL / Jsonnet / YAML / Bash
  -- These binaries are not exported by ./skybuild; install them yourself.
  ---------------------------------------------------------------------------
  lint.linters_by_ft.sh = { 'shellcheck' }
  lint.linters_by_ft.bash = { 'shellcheck' }
  vim.api.nvim_create_autocmd({ 'BufWritePost', 'BufReadPost' }, {
    pattern = { '*.py', '*.sh', '*.bash' },
    callback = function()
      lint.try_lint()
    end,
  })
  ---------------------------------------------------------------------------
  -- Enable. nvim-lspconfig only supplies defaults; nothing starts without this.
  ---------------------------------------------------------------------------
  vim.lsp.enable({
    'clangd',
    'pyright',
    'ruff',
    'ts_ls',
    'eslint',
    'gopls',
    'rust_analyzer',
    'starpls', -- optional; comment out to use buildifier-only for Starlark
    'graphql',
    'terraformls',
    'jsonnet_ls',
    'yamlls',
    'bashls',
  })
