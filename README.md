# yggdrasil-nixos-config

This is my personal NixOS and Home Manager configuration for two machines: a
Lenovo Legion Y7000 IRX9 laptop (`huginn`) and an AMD Ryzen 7 9700X / RTX 3090
desktop (`mjolnir`), both running [Niri] on Wayland. It binds real hardware, storage
and account data, so it is **not a general-purpose template**. Read it as a
reference and take the parts that fit your own machine.

- **System** — `nixosConfigurations.huginn` and `nixosConfigurations.mjolnir`,
  `stateVersion = "26.11"`. A tmpfs root, Btrfs `@nix` / `@persist` subvolumes,
  `disko` for the layout and `preservation` for state that must survive reboots.
  `mjolnir` is exported only after its disk and layout are inspected and confirmed.
- **Hardware** — one shared Intel/AMD/NVIDIA driver closure plus a per-host
  overlay for PRIME, DRM and CPU-specific policy; evaluation never probes the
  machine.
- **Desktop** — Niri with Waybar, Fuzzel, Mako, Foot and Fcitx5/Rime. Stylix resolves
  the selected Base16 palette for the managed desktop.
- **User software** — Home Manager desktop and CLI packages (including OMP and uv), a locked Node.js/pnpm and Rust profile, and on-demand Codex updates
  Browser. Updating it does not rebuild the system or Home Manager.

## Architecture

| Path | Responsibility |
| --- | --- |
| `inventory/` | Host, user, storage, hardware and module paths, with structural validation |
| `hosts/hardware/` | Machine-independent Intel/AMD/NVIDIA driver closure |
| `hosts/huginn/` | Laptop hardware facts, PRIME, DRM path, power and storage |
| `hosts/mjolnir/` | Desktop hardware facts, AMD KVM, power and unbound storage |
| `suites/nixos/` | Shared workstation composition |
| `modules/` | System, network, session, appearance, desktop, Niri, terminal, NixVim and program modules |
| `users/wallyhao/` | Home Manager entry, preferences and persistence whitelist |
| `software/` | Separate flake and lock for the user profile |
| `tests/` | Evaluation contracts, fixtures and QEMU VM checks |

`lib/mk-host.nix` assembles the same modules for each real host, the two system
previews and the VM tests. `nixosConfigurations.<host>` is exported only when that
host's target disk, layout module and confirmation are all present; otherwise only
the portable `nixosModules.huginn` and preview outputs exist.

## Desktop

| Area | Choice |
| --- | --- |
| Session | greetd + tuigreet, `niri-session`, password-protected tty2 rescue |
| Bar, launcher, notifications | Waybar, Fuzzel, Mako |
| Terminal and shell | Foot, Zsh, p10k, tmux, Atuin (local history only) |
| Editor | NixVim with LSP servers and managed themes |
| Input method | Fcitx5 + Rime, configured by the system session |
| Browser and AI tools | Zen Browser, OMP and uv via Home Manager; Codex via the development profile |
| Files and images | Yazi, Zathura, udiskie auto-mount, imv, Satty screenshots |
| Screen recording | OBS Studio via Home Manager |
| Network | NetworkManager + systemd-resolved, Mihomo proxy |
| Audio | PipeWire and WirePlumber |
| Virtual machines | libvirt + QEMU/KVM, `virt-manager`, KVM-accelerated |
| Lock and idle | swaylock, swayidle and the `yggdrasil-lock` user service |

The gaming stack (Steam, GE-Proton, GameMode, Gamescope, MangoHud and the NVIDIA
offload wrapper) is enabled in `hosts/huginn/default.nix`; VM checks turn it off.

## Theme

Choose the Base16 scheme for both hosts by changing the default of
`yggdrasil.appearance.theme` in [`modules/appearance/stylix.nix`](modules/appearance/stylix.nix).
The default is `mulberry`. Available names come from
[`assets/themes/`](assets/themes), where each scheme keeps its colours and
light or dark variant. The same Stylix module defines the shared fonts.
Rebuild and apply a new system generation to change the theme. See
[Operations](docs/operations.md#theme) for the command and session behaviour.

## Daily commands

Run these inside the repository as `wallyhao`; no command takes positional arguments.

| Command | Purpose |
| --- | --- |
| `just` | List the available commands |
| `just check` | Format, lint, path/secret scans, CLI tests and flake evaluation |
| `just build` | Build the `system-preview` toplevel; never installs or activates |
| `just vm` | Build all VM checks, or one selected from the menu |
| `just format` | Rewrite `.nix` files with nixfmt |
| `just apps` | Manage the locked Node.js, pnpm and Rust profile |
| `just codex` | Install or update Codex alone from nixos-unstable |
| `just vpn` | Mihomo status, on/off, node selection and provider import |

`scripts/yggdrasil` provides the non-interactive backend used by the menu and tests. The
user profile lives at `~/.local/state/nix/profiles/profile`; edit
[`software/selection/user-packages.nix`](software/selection/user-packages.nix) to select Home Manager apps for all machines (`common.packages`), just the laptop (`byHost.yggdrasil.packages`), or just the desktop (`byHost.mjolnir.packages`).

## Deployment

The laptop configuration has been built and exercised in VMs, but it has **not**
been installed or activated on the host yet. The desktop's external 1 TB USB SSD
is recorded in `hosts/mjolnir/storage-spec.nix`, so `nixosConfigurations.mjolnir` is
exported, but it has not been installed either. The internal NVMe is not touched.
Both system previews use fixture storage and never select a physical disk. Proxy
subscriptions, saved network connections and other private runtime data are not
part of this repository.

The two hosts are supported; arbitrary machines are not. To adapt another machine,
start from `inventory/`, add a `hosts/<name>/` overlay and storage declaration,
then follow [`docs/deployment.md`](docs/deployment.md). Do not copy the laptop's
disk identifiers, PRIME bus IDs or DRM path to another machine.

The desktop closure can be evaluated and built without touching a disk:

```sh
nix build --no-link --no-update-lock-file path:.#packages.x86_64-linux.system-preview-mjolnir
```

## Checks

`just check` runs nixfmt, deadnix, actionlint, ShellCheck, the CLI suite, repository
scans and flake evaluation. CI repeats those checks and builds the system previews
plus the storage, desktop and refresh checks on every push. The VM suite covers
accounts, persistence, offline boot, desktop, user environment and connectivity;
it runs on manual dispatch.

## Documentation

- [`docs/architecture.md`](docs/architecture.md) — layering, evaluation chain, outputs and state model.
- [`docs/operations.md`](docs/operations.md) — login, boot menu, network, proxy, session and storage.
- [`docs/hardware.md`](docs/hardware.md) — observed devices, PRIME bus IDs and disk layout.
- [`docs/deployment.md`](docs/deployment.md) — private-data copy and installation.
- [`docs/gaming.md`](docs/gaming.md) — optional Steam/Proton stack and hybrid graphics.
- [`modules/README.md`](modules/README.md), [`software/README.md`](software/README.md) — module and profile conventions.

[Niri]: https://github.com/YaLTeR/niri
