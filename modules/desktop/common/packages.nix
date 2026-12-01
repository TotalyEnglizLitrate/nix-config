{
  pkgs,
  outputs,
  ...
}: {
  nixpkgs.overlays = with outputs.overlays; [zen-browser seekey];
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

    zen-browser
    chromium
    firefox-devedition
    signal-desktop
  ];

  commands = {
    browser.package = pkgs.zen-browser;
    fileManager.package = pkgs.nautilus;
  };
}
