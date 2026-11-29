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
  hl(0, "GitSignsAdd", { fg = c.ok, bg = "NONE" })
  hl(0, "GitSignsChange", { fg = c.warn, bg = "NONE" })
  hl(0, "GitSignsDelete", { fg = c.err, bg = "NONE" })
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
        minimal_mode = true,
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
      scope = { enabled = false },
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
      { "<leader>fb", "<cmd>Telescope buffers<cr>", desc = "Відкриті буфери" },
      { "<leader>fd", "<cmd>Telescope diagnostics<cr>", desc = "Діагностика" },
    },
    config = function()
      local telescope = require("telescope")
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
        },
      })
      pcall(telescope.load_extension, "fzf")
    end,
  },

  {
    name = "nvim-autopairs",
    dir = p.autopairs,
    event = "InsertEnter",
    opts = {},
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
        preset = "default",
        ["<CR>"] = { "accept", "fallback" },
        ["<Tab>"] = { "select_next", "snippet_forward", "fallback" },
        ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
      },
      appearance = {
        nerd_font_variant = "mono",
      },
      completion = {
        list = {
          selection = {
            preselect = false,
            auto_insert = false,
          },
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
      sources = {
        default = { "lsp", "path", "snippets", "buffer" },
      },
    },
  },
}
