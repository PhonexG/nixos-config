-- Treesitter (grammars are pre-built by Nix; Neovim 0.12 uses built-in vim.treesitter.start)
local ok_ts, ts = pcall(require, "nvim-treesitter")
if ok_ts then
  ts.setup()
end

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("nix_treesitter", { clear = true }),
  callback = function(ev)
    if pcall(vim.treesitter.start, ev.buf) and ok_ts then
      vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
  end,
})

-- Remove Neovim 0.11 default `gr*` mappings so `gr` (references) fires without timeout delay
for _, lhs in ipairs({ "grn", "gra", "grr", "gri", "grt" }) do
  pcall(vim.keymap.del, "n", lhs)
end
pcall(vim.keymap.del, "x", "gra")

-- Clean, unobtrusive diagnostics
vim.diagnostic.config({
  severity_sort = true,
  update_in_insert = false,
  virtual_text = {
    prefix = "●",
    spacing = 2,
  },
  float = {
    border = "rounded",
    source = "if_many",
  },
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = "󰅚",
      [vim.diagnostic.severity.WARN] = "󰀪",
      [vim.diagnostic.severity.INFO] = "󰋽",
      [vim.diagnostic.severity.HINT] = "󰌶",
    },
  },
})

-- Merge blink.cmp capabilities into all LSP clients
local capabilities = vim.lsp.protocol.make_client_capabilities()
local ok_blink, blink = pcall(require, "blink.cmp")
if ok_blink then
  capabilities = blink.get_lsp_capabilities(capabilities)
end

vim.lsp.config("*", {
  capabilities = capabilities,
})

-- Server-specific overrides (tuned to stay light on CPU & RAM)
vim.lsp.config("lua_ls", {
  settings = {
    Lua = {
      runtime = { version = "LuaJIT" },
      diagnostics = { globals = { "vim" } },
      completion = { callSnippet = "Replace" },
      hint = { enable = true },
      workspace = {
        checkThirdParty = false,
        library = { vim.env.VIMRUNTIME .. "/lua" },
        maxPreload = 1000,
        preloadFileSize = 150,
      },
      telemetry = { enable = false },
    },
  },
})

vim.lsp.config("pyright", {
  settings = {
    pyright = {
      -- Let ruff handle import organization
      disableOrganizeImports = true,
    },
    python = {
      analysis = {
        typeCheckingMode = "basic",
        diagnosticMode = "openFilesOnly",
        autoSearchPaths = true,
        autoImportCompletions = true,
        useLibraryCodeForTypes = true,
      },
    },
  },
})

vim.lsp.config("ruff", {
  on_attach = function(client)
    -- Let pyright handle hover documentation
    client.server_capabilities.hoverProvider = false
  end,
})

vim.lsp.config("clangd", {
  cmd = {
    "clangd",
    "--background-index=false",
    "--malloc-trim",
    "-j=2",
    "--completion-style=detailed",
    "--header-insertion=iwyu",
    "--function-arg-placeholders",
  },
})

vim.lsp.config("nil_ls", {
  settings = {
    ["nil"] = {
      formatting = {
        command = { "nixfmt" },
      },
    },
  },
})

-- Enable language servers (binaries provided via Nix in home/neovim.nix)
vim.lsp.enable({
  "pyright",
  "ruff",
  "clangd",
  "nil_ls",
  "lua_ls",
  "bashls",
})

-- Buffer-local LSP keymaps (only active when an LSP attaches)
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(event)
    local map = function(mode, lhs, rhs, desc)
      vim.keymap.set(mode, lhs, rhs, { buffer = event.buf, desc = desc })
    end

    map("n", "gd", vim.lsp.buf.definition, "Перейти до визначення")
    map("n", "gD", vim.lsp.buf.declaration, "Перейти до оголошення")
    map("n", "gt", vim.lsp.buf.type_definition, "Перейти до типу")
    map("n", "gr", function()
      local ok_tb, tb = pcall(require, "telescope.builtin")
      if ok_tb then
        tb.lsp_references()
      else
        vim.lsp.buf.references()
      end
    end, "Посилання")
    map("n", "gi", vim.lsp.buf.implementation, "Реалізація")
    map("n", "K", vim.lsp.buf.hover, "Документація")
    map("n", "<leader>rn", vim.lsp.buf.rename, "Перейменувати")
    map({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, "Дії з кодом")
    map("n", "<leader>d", vim.diagnostic.open_float, "Діагностика рядка")
    map("n", "<leader>f", function()
      vim.lsp.buf.format({ async = true })
    end, "Форматувати буфер")
    map("n", "<leader>lh", function()
      local enabled = vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf })
      vim.lsp.inlay_hint.enable(not enabled, { bufnr = event.buf })
    end, "Підказки типів (Inlay Hints)")
    map("n", "[d", function()
      vim.diagnostic.jump({ count = -1 })
    end, "Попередня діагностика")
    map("n", "]d", function()
      vim.diagnostic.jump({ count = 1 })
    end, "Наступна діагностика")
    map("n", "[e", function()
      vim.diagnostic.jump({ count = -1, severity = vim.diagnostic.severity.ERROR })
    end, "Попередня помилка")
    map("n", "]e", function()
      vim.diagnostic.jump({ count = 1, severity = vim.diagnostic.severity.ERROR })
    end, "Наступна помилка")
  end,
})
