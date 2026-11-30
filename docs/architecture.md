# Architecture

Yggdrasil has two hosts
(`huginn`, the Intel/NVIDIA laptop, and `mjolnir`, the AMD/NVIDIA desktop) and one
normal user (`wallyhao`); the same assembly is used for the real hosts,
`system-preview`, and the VM checks.

## Layering

```text
inventory/
  default.nix              host/user data, hardware modules and module paths
  schema.nix               structural validation and storage gate

lib/
  mk-host.nix              the system assembly function
  deployment.nix           serializable per-host deployment state

hosts/
  storage-layout.nix       shared disko partitions, Btrfs subvolumes and tmpfs root

hosts/hardware/
  portable.nix             machine-independent Intel/AMD/NVIDIA driver closure

hosts/huginn/
  default.nix              host policy; imports the workstation suite
  hardware.nix             observed facts, PRIME, DRM path, laptop initrd
  power.nix                host-specific TLP parameters
  storage-spec.nix         target disk, layout module, confirmation
  storage.nix              supplies target disk and existing labels to the shared layout

hosts/mjolnir/
  default.nix              host policy; imports the workstation suite
  hardware.nix             observed facts, PRIME offload, AMD KVM, desktop initrd
  power.nix                desktop TLP parameters
  storage-spec.nix         external USB target, layout module, confirmation
  storage.nix              supplies target disk and existing labels to the shared layout

suites/nixos/
  workstation.nix          shared system and graphical modules, Home Manager bridge

modules/
  system/                  identity, accounts, boot, platform, hardware
                           options, virtualisation, foundation, memory,
                           persistence
  system/nixos-cli.nix     shared CLI checkout path and refresh wrapper
  network/                 NetworkManager, resolved, firewall, Mihomo proxy
  power.nix                TLP and power policy
  session/                 graphical session, PAM, portals, audio,
                           system input method
  appearance/              Stylix, login, TTY appearance and assets
  desktop/                 Home Manager desktop options, theme, Waybar,
                           Fuzzel, Mako, clipboard, lock, cursor, disk
                           automount, and the profile session PATH/XDG
                           environment
  niri/                    Niri configuration, actions, bindings,
                           single-window service and script
  terminal/                Foot, Zsh, terminal tools and p10k
  nixvim/                  NixVim editor, LSP servers and CSS resources
  programs/                user application configuration
  isaac/                   Isaac Sim / Isaac Lab FHS environment and launchers
  gaming.nix               Steam, GE-Proton, GameMode, Gamescope, XWayland

users/wallyhao/
  home.nix                 imports desktop, niri, terminal, nixvim, programs, isaac
  preferences.nix          user preferences
  persistence.nix          user persistent directories
  bootstrap-password.nix   local initial-hash loader

software/
  flake.nix                independent nixpkgs pin for the user profile
  package-set.nix          individually exposed user-profile packages
  policy.nix               explicit unfree allowlist
  packages/                local package recipes
    zen.nix
  selection/
    user-packages.nix      Home Manager application selection
  bootstrap/
    packages               per-package store paths for first install
    fingerprint            declaration/cache consistency check
    legacy-workstations.json

tests/
  eval/                    Nix evaluation contracts
  vm/                      QEMU VM tests
  fixtures/                virtual hardware and virtual storage
```

Only `modules/` has public modules. A complex module is a directory with one
`default.nix` entry point; a simple module is one `.nix` file. Consumers import
the directory, not its internal files. Resources live with the module that owns
them.

## Evaluation chain

`flake.nix` imports `flake/hosts.nix`, `flake/modules.nix`,
`flake/checks.nix`, and `flake/development.nix` through flake-parts.

The real systems are assembled from:

```text
inventory.hosts.<name>
  ├─ system, hostName, stateVersion
  ├─ hardwareModules = [ shared portable closure, host overlay ]
  ├─ hostModule = hosts/<name>
  ├─ users = [ "wallyhao" ]
  └─ storage = hosts/<name>/storage-spec.nix
```

`inventory.hosts.huginn` uses `hosts/hardware/portable.nix` plus
`hosts/huginn/hardware.nix`; `inventory.hosts.mjolnir` uses the same shared
closure plus `hosts/mjolnir/hardware.nix`. Hardware selection is explicit and is
never inferred during evaluation.

```text
inventory.users.wallyhao
  ├─ uid, home, login shell, groups
  ├─ initialHashedPassword
  ├─ homeModule = users/wallyhao/home.nix
  ├─ persistenceModule = users/wallyhao/persistence.nix
  └─ homeStateVersion
```

`lib/mk-host.nix` evaluates that data and builds a `nixosSystem` with these
modules:

```text
preservation.nixosModules.preservation
stylix.nixosModules.stylix
nixos-cli.nixosModules.nixos-cli
host.hostModule
hardwareModules...
identityModule
home-manager.nixosModules.home-manager
users/wallyhao/persistence.nix
disko.nixosModules.disko + storageModule   (only when storage is passed)
```

`identityModule` is generated in `mk-host.nix`; it supplies `yggdrasil.hostName`,
`yggdrasil.stateVersion`, user identity, home module, and Home Manager state
version. `modules/system/identity.nix` maps the system fields, while
`modules/system/home-manager.nix` creates:

```text
home-manager.users.wallyhao
  ├─ imports = [ users/wallyhao/home.nix ]
  ├─ home.username
  ├─ home.homeDirectory
  └─ home.stateVersion
```

`users/wallyhao/home.nix` imports the public Home Manager modules directly.
`modules/desktop/default.nix` owns the `yggdrasil.desktop` Home Manager options and
imports the desktop components. `modules/system/home-manager.nix` bridges the
same identity into Home Manager.

## Host path

```text
inventory.hosts.<name>.hostModule
  -> hosts/<name>/default.nix
     -> suites/nixos/workstation.nix
        -> modules/system
        -> modules/system/nixos-cli.nix
        -> modules/network
        -> modules/power.nix
        -> modules/appearance
        -> modules/session
        -> modules/gaming.nix
        -> modules/system/home-manager.nix
     -> hosts/<name>/power.nix
```

Each host binds its target disk and labels in `hosts/<name>/storage.nix`. The shared
`hosts/hardware/portable.nix` leaves PRIME, fixed DRM paths and CPU-specific
KVM modules to `hosts/<name>/hardware.nix`.

## System and user ownership

System modules own boot, accounts, networking, proxy, power, persistence,
login, portals, audio, virtualisation, and the system Stylix configuration.

Home Manager modules own the user Niri configuration, Waybar, Fuzzel, Mako,
Foot, Fcitx5, clipboard, lock/idle services, automatic removable-disk
mounting through udiskie, NixVim, and user tools. The shared NixOS Stylix module
selects one Base16 scheme and sets the fonts. Stylix generates the console,
Foot, GTK, and swaylock themes. Custom application modules keep their layouts
and generate their own files from the same resolved Base16 palette via
`config.yggdrasil.appearance.colors`. The NixOS and Home Manager generations
carry the resulting configuration and theme assets.

Home Manager supplies everyday CLI and desktop applications, including OMP
(`packages/oh-my-pi.nix`) and uv from the system nixpkgs. The separate software
flake supplies the locked Node.js 24, pnpm and Rust (rustc, cargo, rustfmt,
clippy) profile packages. `just codex` manages a single additional user profile
entry tracking nixos-unstable.

The user software profile is separate from both layers:

```text
software/flake.nix
  -> packages.x86_64-linux.<name>
       -> one profile entry per declared package
       -> bootstrap/packages provides the matching offline closure paths
```

It has its own `software/flake.lock`. `just apps` (install is the default menu
choice) manages `~/.local/state/nix/profiles/profile`; NixOS and Home Manager do
not install that profile. The script only reconciles entries owned by the Yggdrasil
software flake and preserves manually installed entries.

## State model

The root filesystem is tmpfs. Storage provides separate `/nix`, `/persist`,
and ESP filesystems. `preservation` binds persistent state from `/persist`
back into the tmpfs root, including:

```text
/persist/var/lib/nixos
/persist/var/lib/userborn
/persist/var/lib/bluetooth
/persist/var/lib/tlp
/persist/var/lib/systemd
/persist/var/lib/libvirt
/persist/var/log/journal
/persist/etc/NetworkManager/system-connections
/persist/etc/machine-id
/persist/home/wallyhao/Workspace
/persist/home/wallyhao/Documents
/persist/home/wallyhao/Downloads
/persist/home/wallyhao/Pictures
/persist/home/wallyhao/Videos
/persist/home/wallyhao/.config/obs-studio
/persist/home/wallyhao/.config/zathura
/persist/home/wallyhao/.local/share/zathura
/persist/home/wallyhao/.local/share/folio/isaac
/persist/home/wallyhao/.local/state/folio/isaac
/persist/home/wallyhao/.cache/folio/isaac
/persist/home/wallyhao/.local/state/nix
/persist/home/wallyhao/.local/share/Steam
```

User-specific directories are listed in `users/wallyhao/persistence.nix`; the
three `folio/isaac` paths exist only on hosts with `yggdrasil.isaac.enable` set
(currently `mjolnir`).
The user password database is under `/var/lib/nixos`; userborn runs after the
preservation early mounts.

## Flake outputs

| Output | Current behavior |
| --- | --- |
| `nixosConfigurations.huginn` | real laptop; only when its deployment is installable |
| `nixosConfigurations.mjolnir` | real desktop; only when its disk/layout are confirmed |
| `nixosConfigurations.hearth` | compatibility alias for `huginn` |
| `nixosModules.default` | preservation + capability modules |
| `nixosModules.huginn` | portable host modules without storage |
| `nixosModules.hearthLaptop` | compatibility alias |
| `lib.deployments.<host>` | per-host serializable deployment state |
| `lib.yggdrasil.deployment` | compatibility alias for `lib.deployments.huginn` |
| `lib.hearth.deployment` | compatibility alias |
| `packages.x86_64-linux.system-preview` | laptop hardware + fixture storage |
| `packages.x86_64-linux.system-preview-mjolnir` | desktop hardware + fixture storage |
| `checks.x86_64-linux.storage-layout` | Huginn storage binding + disko script parse |
| `checks.x86_64-linux.hardware-profiles` | shared closure and both host overlays |
| `checks.x86_64-linux.desktop-config` | Niri/Foot/NixVim config checks |
| `checks.x86_64-linux.eval-contracts` | inventory, deployment and daemon-conflict gates |
| `checks.x86_64-linux.vm-*` | accounts, persistence, offline boot, desktop, network |

## Deployment gate

`lib/deployment.nix` derives `storageBound` per host from:

```text
targetDisk != null
layoutModule != null
layoutConfirmed == true
```

`nixosConfigurations.<host>` is exported only when that host's condition holds.
`mjolnir` is deliberately unbound until its disk is inspected.
`system-preview` and `system-preview-mjolnir` always use
`tests/fixtures/storage.nix` and never select a real disk. VM tests use the
fixtures under `tests/fixtures/`; no fixture value is written into
`hosts/<name>/storage-spec.nix`.
