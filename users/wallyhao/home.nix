{
  config,
  osConfig,
  pkgs,
  ...
}:
{
  imports = [
    ../../modules/desktop
    ../../modules/niri
    ../../modules/terminal
    ../../modules/nixvim
    ../../modules/programs
    ../../modules/isaac
    ./git.nix
    ./preferences.nix
  ];

  home.packages =
    let
      selected = (import ../../software/selection/user-packages.nix osConfig.yggdrasil.hostName).packages;
      localPackages = {
        zen = import ../../software/packages/zen.nix { inherit pkgs; };
        oh-my-pi = pkgs.callPackage ../../packages/oh-my-pi.nix { };
        inherit (pkgs.linuxPackages) turbostat;
      };
    in
    map (name: localPackages.${name} or pkgs.${name}) selected
    ++ (with pkgs; [
      gh
      git
      yazi
      eza
      bat
      fd
      ripgrep
      fzf
      zoxide
      jq
      unzip
      grim
      slurp
      satty
      atuin
      tmux
      (pkgs.callPackage ../../packages/qwerty-learner.nix {
        inherit (config.yggdrasil.appearance) colors;
        inherit (config.stylix) polarity;
      })
    ]);
}
