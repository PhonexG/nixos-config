{
  imports = [
    # --- Базова система, запуск та швидкодія ---
    ./boot.nix
    ./core.nix
    ./user.nix

    # --- Залізо, живлення, аудіо, диски ---
    ./hardware.nix
    ./power.nix
    ./audio.nix
    ./storage.nix
    ./gaming.nix

    # --- Графічна сесія та шрифти ---
    ./desktop.nix
    ./fonts.nix
    ./clipboard.nix

    # --- Оболонка, пакети, розробка та синхронізація ---
    ./terminal.nix
    ./packages.nix
    ./dev.nix
    ./sync.nix
  ];
}
