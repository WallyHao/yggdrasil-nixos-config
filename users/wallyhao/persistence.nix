{
  config,
  lib,
  ...
}:
let
  isaacEnabled = config.yggdrasil.isaac.enable;
in
{
  preservation.preserveAt."/persist".users.wallyhao.directories = [
    {
      directory = ".config/fcitx5";
      mode = "0700";
    }
    {
      directory = ".local/share/fcitx5";
      mode = "0700";
    }
    {
      directory = ".omp";
      mode = "0700";
    }
    {
      directory = ".config/zen";
      mode = "0700";
    }
    {
      # The desktop app stores its settings and IndexedDB practice records here.
      directory = ".local/share/qwerty-learner";
      mode = "0700";
    }
    {
      # gh keeps the host registry (hosts.yml) and its config here. The OAuth
      # token lives in the keyring below, but without hosts.yml gh reports no
      # authenticated hosts on every boot.
      directory = ".config/gh";
      mode = "0700";
    }
    {
      # OBS profiles, scenes and global settings. Recordings default to
      # ~/Videos, which is preserved below.
      directory = ".config/obs-studio";
      mode = "0700";
    }
    {
      # Zathura stores zathurarc overrides here.
      directory = ".config/zathura";
      mode = "0700";
    }
    {
      # Zathura keeps bookmarks and document history here.
      directory = ".local/share/zathura";
      mode = "0700";
    }
    ".local/state/nix"
    {
      directory = ".local/state/nix/profiles";
      mode = "0755";
    }
    {
      # Keep the maintenance history at its original path across the rename.
      directory = ".local/state/ember-refresh";
      mode = "0700";
    }
    {
      directory = ".local/state/zsh";
      mode = "0700";
    }
    {
      # Retained for rollback only; Yggdrasil never launches or migrates Noctalia.
      directory = ".local/state/noctalia";
      mode = "0700";
    }
    {
      # Steam library, Proton prefixes and shader caches. The tmpfs root
      # would otherwise discard every installed game at shutdown.
      directory = ".local/share/Steam";
      mode = "0700";
    }
    {
      directory = ".local/share/keyrings";
      mode = "0700";
    }
    {
      # Atuin keeps shell history here; never point XDG data at this.
      directory = ".local/share/atuin";
      mode = "0700";
    }
    {
      # zoxide stores the directory history used by z in db.zo.
      directory = ".local/share/zoxide";
      mode = "0700";
    }
    {
      # direnv stores its allow database here. On the tmpfs root every
      # `direnv allow` would otherwise be discarded at reboot, leaving each
      # .envrc blocked again.
      directory = ".local/share/direnv";
      mode = "0700";
    }
    {
      directory = ".local/state/nvim/undo";
      mode = "0700";
    }
    {
      # uv puts interpreter shims and `uv tool install` entry points here; the
      # directory is already on PATH via modules/desktop/profile-session.nix.
      directory = ".local/bin";
      mode = "0700";
    }
    {
      # uv-managed interpreters and installed tools live here; the tmpfs root
      # would otherwise discard every Python on shutdown.
      directory = ".local/share/uv";
      mode = "0700";
    }
    {
      directory = ".cache/uv";
      mode = "0700";
    }
    {
      # pnpm content-addressable store and global bin directory.
      directory = ".local/share/pnpm";
      mode = "0700";
    }
    "Workspace"
    "Documents"
    "Downloads"
    "Pictures"
    "Pictures/Screenshots"
    # OBS Studio's default recording and replay-buffer output.
    "Videos"
  ]
  ++ lib.optionals isaacEnabled [
    {
      # Isaac Lab environments, active manifest and nix-store roots. The
      # Folio namespace is retained so environments copied from a Folio
      # installation keep resolving their existing paths.
      directory = ".local/share/folio/isaac";
      mode = "0700";
    }
    {
      directory = ".local/state/folio/isaac";
      mode = "0700";
    }
    {
      # isaac-setup's uv wheel and source cache.
      directory = ".cache/folio/isaac";
      mode = "0700";
    }
  ];
}
