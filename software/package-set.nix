{ pkgs }:
{
  inherit (pkgs)
    cargo
    clippy
    nodejs_24
    pnpm
    rustc
    rustfmt
    ;
}
