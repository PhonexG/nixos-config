{ pkgs, ... }:

let
  vp = pkgs.vimPlugins;

  treesitter = vp.nvim-treesitter.withPlugins (
    p: with p; [
      bash
      c
      cpp
      css
      fish
      json
      kdl
      lua
      markdown
      markdown_inline
      nix
      python
      toml
      vim
      vimdoc
      yaml
    ]
  );

  lazyPlugins = with vp; [
    nordic-nvim
    lualine-nvim
    mini-icons
    gitsigns-nvim
    indent-blankline-nvim
    telescope-nvim
    telescope-fzf-native-nvim
    plenary-nvim
    nvim-autopairs
    nvim-lspconfig
    blink-cmp
  ];
in
{
  programs.neovim = {
    enable = true;

    withPython3 = false;
    withRuby = false;

    extraPackages = with pkgs; [
      # Search & Telescope
      ripgrep
      fd

      # Language servers & formatters
      pyright
      ruff
      clang-tools
      nil
      nixfmt-rfc-style
      lua-language-server
      bash-language-server
      shellcheck
      shfmt
    ];

    plugins =
      [
        vp.lazy-nvim
        treesitter
      ]
      ++ map (plugin: {
        inherit plugin;
        optional = true;
      }) lazyPlugins;

    extraLuaConfig = ''
      vim.g.mapleader = " "
      vim.g.maplocalleader = " "

      -- Paths to plugins installed via Nix.
      vim.g.nix_plugins = {
        nordic = "${vp.nordic-nvim}",
        lualine = "${vp.lualine-nvim}",
        mini_icons = "${vp.mini-icons}",
        gitsigns = "${vp.gitsigns-nvim}",
        ibl = "${vp.indent-blankline-nvim}",
        telescope = "${vp.telescope-nvim}",
        telescope_fzf = "${vp.telescope-fzf-native-nvim}",
        plenary = "${vp.plenary-nvim}",
        autopairs = "${vp.nvim-autopairs}",
        lspconfig = "${vp.nvim-lspconfig}",
        blink = "${vp.blink-cmp}",
      }

      vim.opt.rtp:prepend("${vp.lazy-nvim}")

      require("config.options")
      require("config.lazy")
      require("config.lsp")
    '';
  };

  xdg.configFile."nvim/lua/config" = {
    source = ./dotfiles/nvim/lua/config;
    recursive = true;
  };
}
