local p = vim.g.nix_plugins

-- Rail Dark palette (matches /etc/nixos/home/themes/rail-dark/palette.toml)
local c = {
  bg_base = "#1e222a",
  bg_surface = "#252a34",
  bg_hover = "#2e3440",
  border = "#3b4252",
  accent = "#88a4d4",
  cyan = "#88c0d0",
  fg = "#cfd6e2",
  muted = "#8b95a7",
  ok = "#a3be8c",
  warn = "#ebcb8b",
  err = "#bf616a",
  purple = "#b48ead",
}

local function apply_rail_dark_highlights()
  local hl = vim.api.nvim_set_hl

  -- Transparent editor background to blend with Kitty (0.91 opacity + blur)
  hl(0, "Normal", { fg = c.fg, bg = "NONE" })
  hl(0, "NormalNC", { fg = c.fg, bg = "NONE" })
  hl(0, "SignColumn", { bg = "NONE" })
  hl(0, "EndOfBuffer", { fg = c.bg_base, bg = "NONE" })
  hl(0, "WinSeparator", { fg = c.bg_hover, bg = "NONE" })

  -- Subtle cursorline & line numbers
  hl(0, "CursorLine", { bg = c.bg_surface })
  hl(0, "CursorLineNr", { fg = c.cyan, bold = true })
  hl(0, "LineNr", { fg = "#4c566a" })
  hl(0, "Visual", { bg = c.bg_hover })

  -- Crisp floating windows & completion menus
  hl(0, "NormalFloat", { fg = c.fg, bg = c.bg_surface })
  hl(0, "FloatBorder", { fg = c.border, bg = c.bg_surface })
  hl(0, "FloatTitle", { fg = c.accent, bg = c.bg_surface, bold = true })
  hl(0, "Pmenu", { fg = c.fg, bg = c.bg_surface })
  hl(0, "PmenuSel", { fg = c.fg, bg = c.bg_hover, bold = true })
  hl(0, "BlinkCmpMenu", { fg = c.fg, bg = c.bg_surface })
  hl(0, "BlinkCmpMenuBorder", { fg = c.border, bg = c.bg_surface })
  hl(0, "BlinkCmpMenuSelection", { fg = c.fg, bg = c.bg_hover, bold = true })
  hl(0, "BlinkCmpDoc", { fg = c.fg, bg = c.bg_surface })
  hl(0, "BlinkCmpDocBorder", { fg = c.border, bg = c.bg_surface })
  hl(0, "BlinkCmpGhostText", { fg = "#5c677d", italic = true })
  hl(0, "BlinkCmpSignatureHelp", { fg = c.fg, bg = c.bg_surface })
  hl(0, "BlinkCmpSignatureHelpBorder", { fg = c.border, bg = c.bg_surface })
  hl(0, "BlinkCmpSignatureHelpActiveParameter", { fg = c.cyan, bold = true, underline = true })

  -- Telescope
  hl(0, "TelescopeNormal", { fg = c.fg, bg = c.bg_surface })
  hl(0, "TelescopePromptNormal", { fg = c.fg, bg = c.bg_surface })
  hl(0, "TelescopeResultsNormal", { fg = c.fg, bg = c.bg_surface })
  hl(0, "TelescopePreviewNormal", { fg = c.fg, bg = c.bg_surface })
  hl(0, "TelescopeBorder", { fg = c.border, bg = c.bg_surface })
  hl(0, "TelescopePromptBorder", { fg = c.border, bg = c.bg_surface })
  hl(0, "TelescopeResultsBorder", { fg = c.border, bg = c.bg_surface })
  hl(0, "TelescopePreviewBorder", { fg = c.border, bg = c.bg_surface })
  hl(0, "TelescopePromptTitle", { fg = c.bg_base, bg = c.accent, bold = true })
  hl(0, "TelescopeResultsTitle", { fg = c.bg_base, bg = c.cyan, bold = true })
  hl(0, "TelescopePreviewTitle", { fg = c.bg_base, bg = c.ok, bold = true })
  hl(0, "TelescopeSelection", { fg = c.fg, bg = c.bg_hover, bold = true })
  hl(0, "TelescopeMatching", { fg = c.cyan, bold = true })

  -- Subtle indent guides & git gutter
  hl(0, "IblIndent", { fg = "#2a303c" })
  hl(0, "IblScope", { fg = "#4c566a" })
  hl(0, "GitSignsAdd", { fg = c.ok, bg = "NONE" })
  hl(0, "GitSignsChange", { fg = c.warn, bg = "NONE" })
  hl(0, "GitSignsDelete", { fg = c.err, bg = "NONE" })

  -- Detailed Treesitter & LSP Semantic syntax highlighting (Rail Dark / Nord Aurora+Frost)
  local syn = {
    blue = "#81a1c1",
    teal = "#8fbcbb",
    orange = "#d08770",
    peach = "#dfb89c",
    sky = "#9bb8d3",
    comment = "#667084",
    docstring = "#7a88a1",
  }

  -- Коментарі та докстрінги
  hl(0, "@comment", { fg = syn.comment, italic = true })
  hl(0, "@string.documentation", { fg = syn.docstring, italic = true })
  hl(0, "@comment.todo", { fg = syn.orange, bold = true })
  hl(0, "@comment.note", { fg = c.cyan, bold = true })
  hl(0, "@comment.warning", { fg = c.warn, bold = true })
  hl(0, "@comment.error", { fg = c.err, bold = true })

  -- Ключові слова (визначення vs потік керування)
  hl(0, "@keyword", { fg = syn.blue })
  hl(0, "@keyword.function", { fg = syn.blue, italic = true })
  hl(0, "@keyword.type", { fg = syn.blue })
  hl(0, "@keyword.modifier", { fg = syn.blue, italic = true })
  hl(0, "@keyword.operator", { fg = syn.blue })
  hl(0, "@keyword.return", { fg = c.purple, italic = true })
  hl(0, "@keyword.conditional", { fg = c.purple, italic = true })
  hl(0, "@keyword.repeat", { fg = c.purple, italic = true })
  hl(0, "@keyword.exception", { fg = c.purple, italic = true })
  hl(0, "@keyword.import", { fg = c.purple })

  -- Функції, методи, декоратори та макроси
  hl(0, "@function", { fg = c.cyan })
  hl(0, "@function.call", { fg = c.cyan })
  hl(0, "@function.method", { fg = c.cyan })
  hl(0, "@function.method.call", { fg = c.cyan })
  hl(0, "@function.builtin", { fg = c.cyan, italic = true })
  hl(0, "@function.macro", { fg = syn.orange })
  hl(0, "@attribute", { fg = syn.orange })
  hl(0, "@attribute.builtin", { fg = syn.orange })

  -- Класи, типи та модулі
  hl(0, "@type", { fg = c.warn })
  hl(0, "@type.definition", { fg = c.warn, bold = true })
  hl(0, "@type.builtin", { fg = syn.teal })
  hl(0, "@constructor", { fg = c.warn })
  hl(0, "@module", { fg = syn.teal, italic = true })
  hl(0, "@module.builtin", { fg = syn.teal, italic = true })

  -- Змінні, параметри, поля та константи
  hl(0, "@variable", { fg = c.fg })
  hl(0, "@variable.parameter", { fg = syn.peach, italic = true })
  hl(0, "@variable.member", { fg = syn.sky })
  hl(0, "@property", { fg = syn.sky })
  hl(0, "@variable.builtin", { fg = c.err, italic = true })
  hl(0, "@constant", { fg = syn.orange })
  hl(0, "@constant.builtin", { fg = syn.orange, italic = true })
  hl(0, "@constant.macro", { fg = syn.orange })
  hl(0, "@boolean", { fg = syn.orange, bold = true })
  hl(0, "@number", { fg = c.purple })
  hl(0, "@number.float", { fg = c.purple })

  -- Рядки, спецсимволи, f-рядки, оператори та пунктуація
  hl(0, "@string", { fg = c.ok })
  hl(0, "@string.escape", { fg = c.warn, bold = true })
  hl(0, "@string.regexp", { fg = c.warn })
  hl(0, "@string.special", { fg = c.warn })
  hl(0, "@character", { fg = c.ok })
  hl(0, "@operator", { fg = syn.blue })
  hl(0, "@punctuation.special", { fg = syn.orange })
  hl(0, "@punctuation.bracket", { fg = c.muted })
  hl(0, "@punctuation.delimiter", { fg = c.muted })

  -- Markdown / документація
  hl(0, "@markup.heading", { fg = c.cyan, bold = true })
  hl(0, "@markup.strong", { fg = c.fg, bold = true })
  hl(0, "@markup.italic", { fg = c.fg, italic = true })
  hl(0, "@markup.raw", { fg = c.ok })
  hl(0, "@markup.link.url", { fg = c.accent, underline = true })

  -- LSP Semantic Tokens (щоб pyright/clangd/lua_ls підсилювали деталізацію)
  hl(0, "@lsp.type.class", { link = "@type" })
  hl(0, "@lsp.type.struct", { link = "@type" })
  hl(0, "@lsp.type.enum", { link = "@type" })
  hl(0, "@lsp.type.interface", { link = "@type" })
  hl(0, "@lsp.type.type", { link = "@type" })
  hl(0, "@lsp.type.typeParameter", { fg = syn.teal, italic = true })
  hl(0, "@lsp.type.namespace", { link = "@module" })
  hl(0, "@lsp.type.function", { link = "@function" })
  hl(0, "@lsp.type.method", { link = "@function.method" })
  hl(0, "@lsp.type.macro", { link = "@function.macro" })
  hl(0, "@lsp.type.decorator", { link = "@attribute" })
  hl(0, "@lsp.type.parameter", { link = "@variable.parameter" })
  hl(0, "@lsp.type.property", { link = "@property" })
  hl(0, "@lsp.type.enumMember", { link = "@constant" })
  hl(0, "@lsp.type.variable", { link = "@variable" })
  hl(0, "@lsp.typemod.variable.readonly", { link = "@constant" })
  hl(0, "@lsp.typemod.variable.defaultLibrary", { link = "@variable.builtin" })
  hl(0, "@lsp.typemod.function.defaultLibrary", { link = "@function.builtin" })
  hl(0, "@lsp.typemod.class.defaultLibrary", { link = "@type.builtin" })
end

local lualine_rail_dark = {
  normal = {
    a = { fg = c.bg_base, bg = c.accent, gui = "bold" },
    b = { fg = c.fg, bg = c.bg_hover },
    c = { fg = c.muted, bg = c.bg_surface },
  },
  insert = {
    a = { fg = c.bg_base, bg = c.ok, gui = "bold" },
  },
  visual = {
    a = { fg = c.bg_base, bg = c.purple, gui = "bold" },
  },
  replace = {
    a = { fg = c.bg_base, bg = c.err, gui = "bold" },
  },
  command = {
    a = { fg = c.bg_base, bg = c.warn, gui = "bold" },
  },
  inactive = {
    a = { fg = c.muted, bg = c.bg_surface },
    b = { fg = c.muted, bg = c.bg_surface },
    c = { fg = c.muted, bg = c.bg_surface },
  },
}

return {
  {
    name = "nordic.nvim",
    dir = p.nordic,
    lazy = false,
    priority = 1000,
    config = function()
      require("nordic").colorscheme({
        italic = true,
        italic_comments = true,
        minimal_mode = false,
      })
      apply_rail_dark_highlights()

      vim.api.nvim_create_autocmd("ColorScheme", {
        callback = apply_rail_dark_highlights,
      })
    end,
  },

  {
    name = "mini.icons",
    dir = p.mini_icons,
    lazy = false,
    config = function()
      require("mini.icons").setup()
      require("mini.icons").mock_nvim_web_devicons()
    end,
  },

  {
    name = "lualine.nvim",
    dir = p.lualine,
    lazy = false,
    opts = {
      options = {
        theme = lualine_rail_dark,
        globalstatus = true,
        component_separators = { left = "", right = "" },
        section_separators = { left = "", right = "" },
      },
      sections = {
        lualine_a = { "mode" },
        lualine_b = { "branch" },
        lualine_c = {
          {
            "filename",
            path = 1,
            symbols = { modified = " ●", readonly = " 󰌾", unnamed = "[no name]" },
          },
        },
        lualine_x = {
          {
            "diagnostics",
            symbols = { error = "󰅚 ", warn = "󰀪 ", info = "󰋽 ", hint = "󰌶 " },
          },
          {
            function()
              local clients = vim.lsp.get_clients({ bufnr = 0 })
              if #clients == 0 then
                return ""
              end
              local names = {}
              for _, client in ipairs(clients) do
                table.insert(names, client.name)
              end
              return "󰒋 " .. table.concat(names, ", ")
            end,
            color = { fg = c.cyan },
          },
        },
        lualine_y = { "filetype" },
        lualine_z = { "location" },
      },
    },
  },

  {
    name = "gitsigns.nvim",
    dir = p.gitsigns,
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      signs = {
        add = { text = "▎" },
        change = { text = "▎" },
        delete = { text = "▁" },
        topdelete = { text = "▔" },
        changedelete = { text = "▎" },
      },
      on_attach = function(bufnr)
        local gs = require("gitsigns")
        vim.keymap.set("n", "]h", function()
          gs.nav_hunk("next")
        end, { buffer = bufnr, desc = "Наступна зміна (Git)" })
        vim.keymap.set("n", "[h", function()
          gs.nav_hunk("prev")
        end, { buffer = bufnr, desc = "Попередня зміна (Git)" })
      end,
    },
  },

  {
    name = "indent-blankline.nvim",
    dir = p.ibl,
    event = { "BufReadPost", "BufNewFile" },
    main = "ibl",
    opts = {
      indent = {
        char = "│",
        highlight = "IblIndent",
      },
      scope = {
        enabled = true,
        show_start = false,
        show_end = false,
        highlight = "IblScope",
      },
    },
  },

  {
    name = "plenary.nvim",
    dir = p.plenary,
    lazy = true,
  },

  {
    name = "telescope-fzf-native.nvim",
    dir = p.telescope_fzf,
    lazy = true,
  },

  {
    name = "telescope.nvim",
    dir = p.telescope,
    dependencies = { "plenary.nvim", "telescope-fzf-native.nvim" },
    cmd = "Telescope",
    keys = {
      { "<leader>ff", "<cmd>Telescope find_files<cr>", desc = "Пошук файлів" },
      { "<leader>fg", "<cmd>Telescope live_grep<cr>", desc = "Пошук тексту" },
      { "<leader>fw", "<cmd>Telescope grep_string<cr>", desc = "Пошук слова під курсором" },
      { "<leader>fb", "<cmd>Telescope buffers<cr>", desc = "Відкриті буфери" },
      { "<leader>fr", "<cmd>Telescope oldfiles<cr>", desc = "Нещодавні файли" },
      { "<leader>fs", "<cmd>Telescope lsp_document_symbols<cr>", desc = "Символи у файлі" },
      { "<leader>fd", "<cmd>Telescope diagnostics<cr>", desc = "Діагностика" },
    },
    config = function()
      local telescope = require("telescope")
      local actions = require("telescope.actions")
      telescope.setup({
        defaults = {
          prompt_prefix = "   ",
          selection_caret = " ❯ ",
          entry_prefix = "   ",
          sorting_strategy = "ascending",
          layout_config = {
            horizontal = {
              prompt_position = "top",
              preview_width = 0.55,
            },
            width = 0.85,
            height = 0.80,
          },
          mappings = {
            i = {
              ["<C-j>"] = actions.move_selection_next,
              ["<C-k>"] = actions.move_selection_previous,
              ["<Esc>"] = actions.close,
            },
          },
        },
      })
      pcall(telescope.load_extension, "fzf")
    end,
  },

  {
    name = "nvim-autopairs",
    dir = p.autopairs,
    event = "InsertEnter",
    opts = {
      check_ts = true,
      fast_wrap = {
        map = "<M-e>",
      },
    },
  },

  {
    name = "nvim-lspconfig",
    dir = p.lspconfig,
    lazy = false,
  },

  {
    name = "blink.cmp",
    dir = p.blink,
    lazy = false,
    opts = {
      keymap = {
        preset = "none",
        -- Tab приймає вибране доповнення в 1 натискання (як в IDE) або переходить далі у сніпеті
        ["<Tab>"] = {
          function(cmp)
            if cmp.snippet_active() then
              return cmp.accept()
            else
              return cmp.select_and_accept()
            end
          end,
          "snippet_forward",
          "fallback",
        },
        ["<S-Tab>"] = { "snippet_backward", "fallback" },
        ["<C-y>"] = { "select_and_accept", "fallback" },

        -- Плавна навігація по меню в обидва боки (вниз і вгору)
        ["<C-j>"] = { "select_next", "fallback" },
        ["<C-k>"] = { "select_prev", "fallback" },
        ["<Down>"] = { "select_next", "fallback" },
        ["<Up>"] = { "select_prev", "fallback" },
        ["<C-n>"] = { "select_next", "fallback_to_mappings" },
        ["<C-p>"] = { "select_prev", "fallback_to_mappings" },

        -- Enter не перехоплюється: завжди чистий перенос рядка (без подвійного натискання)
        ["<C-Space>"] = { "show", "show_documentation", "hide_documentation" },
        ["<C-e>"] = { "cancel", "fallback" },
        ["<C-f>"] = { "scroll_documentation_down", "fallback" },
        ["<C-b>"] = { "scroll_documentation_up", "fallback" },
        ["<M-k>"] = { "show_signature", "hide_signature", "fallback" },
      },
      appearance = {
        nerd_font_variant = "mono",
      },
      completion = {
        list = {
          selection = {
            preselect = function()
              return not require("blink.cmp").snippet_active({ direction = 1 })
            end,
            auto_insert = false,
          },
          cycle = {
            from_bottom = true,
            from_top = true,
          },
        },
        accept = {
          auto_brackets = { enabled = true },
        },
        ghost_text = {
          enabled = true,
          show_with_selection = true,
          show_without_selection = false,
          show_with_menu = true,
          show_without_menu = false,
        },
        menu = {
          border = "rounded",
          draw = {
            columns = {
              { "kind_icon" },
              { "label", "label_description", gap = 1 },
              { "kind" },
            },
          },
        },
        documentation = {
          auto_show = true,
          auto_show_delay_ms = 200,
          window = { border = "rounded" },
        },
      },
      signature = {
        enabled = true,
        window = { border = "rounded" },
      },
      sources = {
        default = { "lsp", "path", "snippets", "buffer" },
      },
    },
  },
}
