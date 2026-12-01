{
  pkgs,
  inputs,
  outputs,
  ...
}: {
  nixpkgs.overlays = with outputs.overlays; [helium seekey];
  home.packages = with pkgs; [
    ani-cli
    arrpc
    bibata-cursors
    file-roller
    foliate
    fragments
    kdePackages.okular
    libreoffice-qt-stable
    localsend
    loupe
    nautilus
    obsidian
    pamixer
    pavucontrol
    piper
    playerctl
    qpwgraph
    remmina
    seahorse
    seekey
    syncplay
    vlc
    wl-clipboard
    wlr-randr
    xournalpp

    helium
    chromium
    firefox-devedition
    signal-desktop
  ] ++ [
    inputs.zapfast.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  commands = {
    browser.package = pkgs.helium;
    fileManager.package = pkgs.nautilus;
  };
}
