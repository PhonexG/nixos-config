{ pkgs, settings, ... }:

let
  u = settings.user;
  host = settings.system.hostName;

  rebuildScript = pkgs.writeShellScriptBin "rebuild" ''
    set -euo pipefail

    REPO="/etc/nixos"
    if [ -d "$REPO/.git" ]; then
      ${pkgs.git}/bin/git -C "$REPO" add -A
    fi

    sudo nixos-rebuild switch --flake "$REPO#${host}" "$@"
  '';
  fishShellIntegrations = pkgs.runCommand "fish-shell-integrations.fish" { } ''
    export HOME="$TMPDIR"
    export XDG_CONFIG_HOME="$TMPDIR/config"
    export XDG_CACHE_HOME="$TMPDIR/cache"
    mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
    {
      ${pkgs.nix-your-shell}/bin/nix-your-shell fish
      printf '\n'
      ${pkgs.atuin}/bin/atuin init fish
      printf '\n'
      ${pkgs.carapace}/bin/carapace _carapace fish
    } > "$out"
  '';
in
{
  environment.sessionVariables = {
    EDITOR = u.editor;
    VISUAL = u.editor;
    TERMINAL = u.terminal;
    STARSHIP_CONFIG = "${u.homeDirectory}/.config/themes/current/starship.toml";
  };

  programs.fish = {
    enable = true;
    useBabelfish = true;

    shellInit = ''
      set -g fish_greeting

      set -gx EDITOR ${u.editor}
      set -gx VISUAL ${u.editor}
      set -gx TERMINAL ${u.terminal}

      set -gx SSL_CERT_FILE /etc/ssl/certs/ca-bundle.crt
      set -gx SSL_CERT_DIR /etc/ssl/certs
      set -gx NIX_SSL_CERT_FILE /etc/ssl/certs/ca-bundle.crt

      fish_add_path $HOME/.local/bin
    '';

    shellAliases = {
      ls = "eza --icons --group-directories-first";
      ll = "eza -lah --icons --group-directories-first --git";
      la = "eza -a --icons --group-directories-first";
      lt = "eza --tree --level=2 --icons --group-directories-first";
      cat = "bat --paging=never";
      c = "z";

      # Git
      gs = "git status --short --branch";
      ga = "git add";
      gc = "git commit";
      gp = "git push";
      gl = "git pull";
      gco = "git checkout";
      gb = "git branch";
      gd = "git diff";

      # NixOS
      drybuild = "sudo nixos-rebuild dry-build --flake /etc/nixos#${host}";
      bootbuild = "sudo nixos-rebuild boot --flake /etc/nixos#${host}";
      nixclean = "sudo nix-collect-garbage -d";
      ngen = "sudo nixos-rebuild list-generations";
      nixpins = "echo 'Список закріплених поколінь:'; ls -la /nix/var/nix/gcroots/pinned_system_*";
      settings = "${u.editor} /etc/nixos/settings.nix";

      # Power & Idle
      eco = "sudo toggle-eco";
      ecostat = "toggle-eco --status";
      nolock = "lock-toggle off";
      autolock = "lock-toggle on";
      lockstat = "lock-toggle --status";
      nosleep = "caffeine toggle";
      stayawake = "caffeine toggle";
      caffeine-run = "caffeine run";
      nodim = "screen-awake toggle";
      screenstat = "screen-awake --status";

      ports = "ss -tulpn";
      myip = "ip -brief addr";
      zen = u.browser;
    };

    interactiveShellInit = ''
      # Pre-generated shell integrations (zero subprocesses on startup)
      source ${fishShellIntegrations}

      function nixpin
        set -l current_gen (readlink /nix/var/nix/profiles/system)
        if test -z "$current_gen"
          echo "Помилка: не вдалося знайти поточне системне покоління."
          return 1
        end
        set -l timestamp (date +%Y%m%d_%H%M%S)
        set -l root_path "/nix/var/nix/gcroots/pinned_system_$timestamp"
        echo "Закріплюємо поточне покоління..."
        sudo ln -sfn $current_gen $root_path
        echo "Покоління успішно збережено: $root_path"
      end

      function nixunpin
        if test (count $argv) -eq 0
          echo "Використання: nixunpin <мітка_часу>"
          echo "Доступні закріплення:"
          ls -1 /nix/var/nix/gcroots/pinned_system_*
          return 1
        end
        sudo rm -f /nix/var/nix/gcroots/pinned_system_$argv[1]
        echo "Закріплення для '$argv[1]' знято (тепер його можна видалити через nixclean)."
      end

      function nixswitch
        if test (count $argv) -eq 0
          echo "Використання: nixswitch <номер_покоління>"
          echo "Ось доступні покоління:"
          sudo nixos-rebuild list-generations
          return 1
        end
        set -l gen $argv[1]
        set -l profile_path "/nix/var/nix/profiles/system-$gen-link"
        if test -e $profile_path
          echo "Перемикаємося на покоління №$gen..."
          sudo $profile_path/bin/switch-to-configuration switch
        else
          echo "Покоління №$gen не знайдено або вже видалене."
          return 1
        end
      end

      function nmtui
        nmcli device wifi rescan
        command nmtui $argv
      end
    '';
  };

  users.users.${u.name}.shell = pkgs.fish;

  programs.starship.enable = true;
  programs.zoxide.enable = true;
  programs.direnv.enable = true;
  programs.fzf = {
    fuzzyCompletion = true;
    keybindings = true;
  };

  environment.systemPackages = [ rebuildScript ];
}
