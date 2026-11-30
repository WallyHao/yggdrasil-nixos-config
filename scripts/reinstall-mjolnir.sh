#!/usr/bin/env bash
# Reinstall the desktop (mjolnir) onto the external ZHITAI USB SSD.
#
# Run on huginn with the ZHITAI USB SSD attached:
#   sudo ./scripts/reinstall-mjolnir.sh          # first install (backs up, formats)
#   sudo ./scripts/reinstall-mjolnir.sh update   # later config changes, no format
#
# One `all` run asks once for DESTROY, then backs up and checksum-verifies the
# Folio home's Workspace, builds the mjolnir system, formats only the ZHITAI USB
# SSD, installs nixosConfigurations.mjolnir, restores Workspace into @persist, and
# syncs this checkout into yggdrasil-nixos-config.
#
# `update` builds the current worktree and installs it on the already-installed
# Yggdrasil USB without reformatting or touching /persist data, then syncs this
# repository (including deleted and untracked files) to the target.
#
# The internal NVMe is never referenced. Environment overrides:
#   TARGET_DISK       by-id path of the USB SSD (default: the disk configured
#                     for HOST in nixosConfigurations)
#   TARGET_SERIAL     expected serial (default: ZTE51T0AL262824228)
#   HOST              nixosConfigurations attribute (default: mjolnir)
#   SOURCE_HOME       Folio home containing Workspace (default: auto-detected
#                     from the mounted SYLPHY_ROOT filesystem)
#   SOURCE_USER       user in the auto-detected Folio home (default: folio)
#   BACKUP_DIR        backup destination (default:
#                     /persist/home/wallyhao/backups/forge-workspace)
#   ALLOW_RELABELED=yes  accept non-SYLPHY labels (retry after a failed format)
#   FORCE=yes         skip the interactive DESTROY confirmation
#   SOFTWARE=yes      also build and copy the user software profile
#   PROXY_DATA=copy   copy the private proxy sources (subscription URL and auth)
#                     from PROXY_SOURCE into the target's /persist state
#   PROXY_SOURCE      host proxy state (default /persist/var/lib/hearth-proxy)
#   VERIFY=metadata   size/mtime check only; full content checksum is the default

set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
readonly SCRIPT_DIR
REPO=$(cd -- "$SCRIPT_DIR/.." && pwd)
readonly REPO

TARGET_DISK=${TARGET_DISK:-}
TARGET_SERIAL=${TARGET_SERIAL:-ZTE51T0AL262824228}
HOST=${HOST:-mjolnir}
SOURCE_HOME=${SOURCE_HOME:-}
SOURCE_USER=${SOURCE_USER:-folio}
BACKUP_DIR=${BACKUP_DIR:-/persist/home/wallyhao/backups/forge-workspace}
PROXY_SOURCE=${PROXY_SOURCE:-/persist/var/lib/hearth-proxy}
PROXY_DATA=${PROXY_DATA:-no}
readonly PASSWORD_FILE=$REPO/users/wallyhao/bootstrap-password.local.nix
readonly TARGET_HOME=/mnt/persist/home/wallyhao
readonly REPO_NAME=yggdrasil-nixos-config
readonly HOME_UID=1000
readonly HOME_GID=100

TARGET_REAL=
TARGET_PART1=
TARGET_PART2=
DISKO=
SYSTEM=
UPDATE_MOUNTED=0

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

sync_repository() {
  local workspace="$TARGET_HOME/Workspace"
  local target_repo="$workspace/$REPO_NAME"
  local previous="$workspace/ember-nixos-config"
  local alias

  [ ! -L "$target_repo" ] || die "refusing to sync through symlink $target_repo"
  if [ ! -e "$target_repo" ] && [ ! -L "$previous" ] && [ -f "$previous/flake.nix" ]; then
    mv -T -- "$previous" "$target_repo"
  fi
  mkdir -p -- "$target_repo"

  log "Syncing this checkout to $target_repo"
  rsync -a --delete --exclude='/result' --exclude='/result-*' --exclude='/.direnv/' -- \
    "$REPO/" "$target_repo/"
  [ -f "$target_repo/flake.nix" ] || die "the repository copy is missing from the target"
  [ -s "$target_repo/users/wallyhao/bootstrap-password.local.nix" ] ||
    die "the target repository lacks bootstrap-password.local.nix"
  chown -R "$HOME_UID:$HOME_GID" "$target_repo"

  for alias in "$previous" "$workspace/hearth-nixos-config"; do
    if [ ! -e "$alias" ] && [ ! -L "$alias" ]; then
      ln -sT -- "$REPO_NAME" "$alias"
      chown -h "$HOME_UID:$HOME_GID" "$alias"
    fi
  done
}
need_root() { [ "$(id -u)" -eq 0 ] || die "run as root with sudo"; }

confirm_destroy() {
  if [ "${FORCE:-no}" = yes ]; then
    return
  fi
  local answer
  read -r -p "Type DESTROY to $1: " answer
  [ "$answer" = DESTROY ] || die "aborted"
}

usage() {
  cat <<'EOF'
Usage: reinstall-mjolnir.sh [all|update|backup|verify|check|install]

  all (default)  backup and verify Workspace, then build, prompt DESTROY,
                 format the USB SSD, install mjolnir and restore Workspace
  update   build the current checkout and install it on the existing Yggdrasil
           USB without reformatting; sync this repository to the target
  backup   copy the Folio user's Workspace from the mounted Folio USB to
           BACKUP_DIR, then verify every file by checksum
  verify   re-verify BACKUP_DIR against the Folio USB when it is mounted;
           otherwise check the recorded tree metadata only
  check    validate the target disk, the backup and the mjolnir disk binding
           without changing anything
  install  resume after a completed backup: format, install and restore

Environment overrides: TARGET_DISK, TARGET_SERIAL, HOST, SOURCE_HOME,
SOURCE_USER, BACKUP_DIR, ALLOW_RELABELED=yes, FORCE=yes, SOFTWARE=yes,
PROXY_DATA=copy, PROXY_SOURCE=/persist/var/lib/hearth-proxy,
VERIFY=full|metadata (metadata skips the content checksum and is much faster).
EOF
}

tree_hash() {
  find "$1" -xdev -printf '%P\t%s\t%m\t%U\t%G\t%T@\n' |
    LC_ALL=C sort | sha256sum | awk '{print $1}'
}

detect_source_home() {
  local dev mnt
  if [ -n "$SOURCE_HOME" ]; then
    [ -d "$SOURCE_HOME/Workspace" ] || die "missing $SOURCE_HOME/Workspace"
    return
  fi
  dev=$(blkid -L SYLPHY_ROOT 2>/dev/null || true)
  [ -n "$dev" ] || die "no filesystem labeled SYLPHY_ROOT is present; connect the Folio USB or set SOURCE_HOME"
  mnt=$(findmnt -rno TARGET --source "$dev" | head -n1)
  [ -n "$mnt" ] || die "SYLPHY_ROOT is not mounted; mount it or set SOURCE_HOME"
  SOURCE_HOME=$mnt/home/$SOURCE_USER
  [ -d "$SOURCE_HOME/Workspace" ] || die "missing $SOURCE_HOME/Workspace"
}

require_target() {
  if [ -z "$TARGET_DISK" ]; then
    TARGET_DISK=$(nix --extra-experimental-features 'nix-command flakes' eval --raw \
      --no-update-lock-file "path:$REPO#nixosConfigurations.$HOST.config.disko.devices.disk.main.device") ||
      die "could not resolve the target disk for $HOST; set TARGET_DISK"
  fi
  [ -b "$TARGET_DISK" ] || die "target disk not found: $TARGET_DISK"
  TARGET_REAL=$(readlink -f -- "$TARGET_DISK")
  [ -b "$TARGET_REAL" ] || die "target disk not found: $TARGET_DISK"

  local transport serial size part1 part2 label1 label2 probe source parent
  transport=$(lsblk -dno TRAN "$TARGET_REAL" | tr -d ' ')
  [ "$transport" = usb ] || die "refusing: $TARGET_DISK is not a USB device (TRAN=${transport:-unknown})"

  serial=$(lsblk -dno SERIAL "$TARGET_REAL" | tr -d ' ')
  [ "$serial" = "$TARGET_SERIAL" ] ||
    die "refusing: $TARGET_REAL serial is '${serial:-unknown}', expected $TARGET_SERIAL"

  size=$(lsblk -b -dno SIZE "$TARGET_REAL" | tr -d ' ')
  [ "${size:-0}" -ge 900000000000 ] ||
    die "refusing: $TARGET_REAL is only ${size:-0} bytes; the intended disk is a 1 TB SSD"

  part1=$(lsblk -lnpo NAME "$TARGET_REAL" | sed -n 2p)
  part2=$(lsblk -lnpo NAME "$TARGET_REAL" | sed -n 3p)
  TARGET_PART1=$part1
  TARGET_PART2=$part2
  label1=$(lsblk -no LABEL "$part1" 2>/dev/null | tr -d ' ')
  label2=$(lsblk -no LABEL "$part2" 2>/dev/null | tr -d ' ')
  local expected_labels=no
  if { [ "$label1" = SYLPHY_EFI ] && [ "$label2" = SYLPHY_ROOT ]; } ||
    { [ "$label1" = EMBER_EFI ] && [ "$label2" = EMBER_SYSTEM ]; }; then
    expected_labels=yes
  fi
  if [ "$expected_labels" != yes ]; then
    [ "${ALLOW_RELABELED:-no}" = yes ] ||
      die "refusing: labels are '${label1:-none}'/'${label2:-none}', expected SYLPHY_EFI/SYLPHY_ROOT or EMBER_EFI/EMBER_SYSTEM (set ALLOW_RELABELED=yes only for another retry)"
  fi

  # The target must not back any mounted part of the running system.
  for probe in / /nix /persist /boot /home/wallyhao/Workspace; do
    source=$(findmnt -no SOURCE --target "$probe" 2>/dev/null | sed 's/\[.*//')
    [ -n "$source" ] && [ -b "$source" ] || continue
    parent=$(lsblk -no pkname "$source" 2>/dev/null | tr -d ' ')
    [ -n "$parent" ] || parent=$(basename "$source")
    if [ "$parent" = "$(basename "$TARGET_REAL")" ]; then
      die "refusing: $probe is on $TARGET_REAL (the running system)"
    fi
  done
}

confirm_host_disk() {
  local expected
  expected=$(nix --extra-experimental-features 'nix-command flakes' eval --raw \
    --no-update-lock-file "path:$REPO#nixosConfigurations.$HOST.config.disko.devices.disk.main.device")
  [ "$expected" = "$TARGET_DISK" ] ||
    die "refusing: nixosConfigurations.$HOST formats '$expected', not $TARGET_DISK"
}

write_manifest() {
  local files bytes
  files=$(find "$BACKUP_DIR/Workspace" -xdev | wc -l)
  bytes=$(du -sb -- "$BACKUP_DIR/Workspace" | awk '{print $1}')
  {
    printf 'created=%s\n' "$(date -Is)"
    printf 'source=%s\n' "$SOURCE_HOME/Workspace"
    printf 'destination=%s\n' "$BACKUP_DIR/Workspace"
    printf 'source_uuid=%s\n' "$(findmnt -no UUID --target "$SOURCE_HOME/Workspace" | tr -d ' ')"
    printf 'target_disk=%s\n' "$TARGET_DISK"
    printf 'target_serial=%s\n' "$TARGET_SERIAL"
    printf 'files=%s\n' "$files"
    printf 'verify_mode=%s\n' "${VERIFY:-full}"
    printf 'bytes=%s\n' "$bytes"
    printf 'tree_sha256=%s\n' "$(tree_hash "$BACKUP_DIR/Workspace")"
  } >"$BACKUP_DIR/manifest.txt"
}

check_backup() {
  [ -d "$BACKUP_DIR/Workspace" ] || die "no backup in $BACKUP_DIR; run the backup command first"
  [ -s "$BACKUP_DIR/manifest.txt" ] || die "missing $BACKUP_DIR/manifest.txt; run the backup command first"

  local expected actual source parent
  expected=$(sed -n 's/^tree_sha256=//p' "$BACKUP_DIR/manifest.txt")
  actual=$(tree_hash "$BACKUP_DIR/Workspace")
  [ -n "$expected" ] && [ "$expected" = "$actual" ] ||
    die "backup metadata does not match its manifest; rerun backup"

  source=$(findmnt -no SOURCE --target "$BACKUP_DIR" | sed 's/\[.*//')
  if [ -n "$source" ] && [ -b "$source" ]; then
    parent=$(lsblk -no pkname "$source" 2>/dev/null | tr -d ' ')
    [ -n "$parent" ] || parent=$(basename "$source")
    [ "$parent" != "$(basename "$TARGET_REAL")" ] ||
      die "BACKUP_DIR is on the target disk; move it to another filesystem"
  fi
}

compare_with_source() {
  local log_file=$BACKUP_DIR/verify.log
  local rc=0 start sentinel heartbeat=
  local -a rsync_args=(-aHAXn --numeric-ids --itemize-changes)
  if [ "${VERIFY:-full}" = metadata ]; then
    log "Verifying sizes and modification times only (VERIFY=metadata)"
  else
    rsync_args+=(--checksum)
    log "Verifying every file by content checksum against $SOURCE_HOME/Workspace"
    log "This reads both copies; it prints nothing per file and can take tens of minutes."
  fi
  if [ -t 2 ]; then
    start=$(date +%s)
    sentinel=$(mktemp)
    (
      while [ ! -e "$sentinel" ]; do
        sleep 10
        if [ -e "$sentinel" ]; then
          break
        fi
        printf '\r  verifying... %ss elapsed' "$(( $(date +%s) - start ))" >&2
      done
    ) &
    heartbeat=$!
  fi
  if rsync "${rsync_args[@]}" -- \
    "$SOURCE_HOME/Workspace/" "$BACKUP_DIR/Workspace/" >"$log_file" 2>&1; then
    rc=0
  else
    rc=$?
  fi
  if [ -n "$heartbeat" ]; then
    touch "$sentinel"
    kill "$heartbeat" 2>/dev/null || true
    wait "$heartbeat" 2>/dev/null || true
    rm -f "$sentinel"
    printf '\r\033[K' >&2
  fi
  if [ "$rc" -ne 0 ]; then
    cat "$log_file" >&2
    die "checksum verification failed; see $log_file"
  fi
  if [ -s "$log_file" ]; then
    cat "$log_file" >&2
    die "backup does not match the source; see $log_file"
  fi
  log "Checksum verification passed"
}

backup() {
  need_root
  detect_source_home
  mkdir -p "$BACKUP_DIR"

  local source parent
  source=$(findmnt -no SOURCE --target "$BACKUP_DIR" | sed 's/\[.*//')
  if [ -b "$TARGET_DISK" ] && [ -n "$source" ] && [ -b "$source" ]; then
    parent=$(lsblk -no pkname "$source" 2>/dev/null | tr -d ' ')
    [ -n "$parent" ] || parent=$(basename "$source")
    [ "$parent" != "$(basename "$(readlink -f -- "$TARGET_DISK")")" ] ||
      die "BACKUP_DIR is on the target disk; choose another filesystem"
  fi

  local required available
  required=$(du -s -B1 -- "$SOURCE_HOME/Workspace" | awk '{print $1}')
  required=$((required + 5 * 1024 * 1024 * 1024))
  available=$(df -B1 --output=avail -- "$BACKUP_DIR" | tail -n1 | tr -d ' ')
  [ "${available:-0}" -ge "$required" ] ||
    die "need about $((required / 1024 / 1024 / 1024)) GiB free in $BACKUP_DIR; found $((available / 1024 / 1024 / 1024)) GiB"

  log "Copying $SOURCE_HOME/Workspace to $BACKUP_DIR/Workspace"
  rsync -aHAX --numeric-ids --info=progress2 -- \
    "$SOURCE_HOME/Workspace/" "$BACKUP_DIR/Workspace/" ||
    die "rsync failed"

  compare_with_source
  write_manifest
  sync

  if [ -n "${SUDO_UID:-}" ]; then
    chown "$SUDO_UID:${SUDO_GID:-$SUDO_UID}" "$BACKUP_DIR" "$BACKUP_DIR/manifest.txt"
    if [ -e "$BACKUP_DIR/verify.log" ]; then
      chown "$SUDO_UID:${SUDO_GID:-$SUDO_UID}" "$BACKUP_DIR/verify.log"
    fi
  fi
  log "Backup verified: $BACKUP_DIR"
  grep -E '^(files|bytes|tree_sha256)=' "$BACKUP_DIR/manifest.txt"
}

verify_backup() {
  need_root
  local dev mnt
  require_target
  check_backup
  if [ -n "$SOURCE_HOME" ] && [ -d "$SOURCE_HOME/Workspace" ]; then
    compare_with_source
  elif dev=$(blkid -L SYLPHY_ROOT 2>/dev/null) &&
    mnt=$(findmnt -rno TARGET --source "$dev" 2>/dev/null | head -n1) &&
    [ -n "$mnt" ] && [ -d "$mnt/home/$SOURCE_USER/Workspace" ]; then
    SOURCE_HOME=$mnt/home/$SOURCE_USER
    compare_with_source
  else
    log "SYLPHY_ROOT is not mounted; metadata check passed"
  fi
}

preflight() {
  need_root
  require_target
  check_backup
  confirm_host_disk
  log "Preflight passed"
  log "Target: $TARGET_REAL ($(lsblk -dno MODEL "$TARGET_REAL" | tr -s ' '))"
  log "Backup: $BACKUP_DIR (manifest and metadata match)"
  log "Host:   $HOST -> $TARGET_DISK"
}

unmount_target() {
  local mountpoint
  local -a mounts ordered
  mapfile -t mounts < <(lsblk -lnpo MOUNTPOINTS "$TARGET_REAL" | sed 's/^ *//' | grep -v '^$')
  ordered=()
  for ((i = ${#mounts[@]} - 1; i >= 0; i--)); do
    ordered+=("${mounts[$i]}")
  done
  for mountpoint in "${ordered[@]}"; do
    case "$mountpoint" in
      / | /nix | /persist | /boot) die "refusing to unmount $mountpoint" ;;
    esac
    case "$BACKUP_DIR/" in "$mountpoint"/*) die "BACKUP_DIR is inside $mountpoint" ;; esac
    case "$REPO/" in "$mountpoint"/*) die "the repository is inside $mountpoint" ;; esac
    log "Unmounting $mountpoint"
    umount "$mountpoint" 2>/dev/null || umount -l "$mountpoint"
  done

  if lsblk -lnpo MOUNTPOINTS "$TARGET_REAL" | grep -q '[^[:space:]]'; then
    lsblk -o NAME,MOUNTPOINTS "$TARGET_REAL" >&2
    die "the target disk is still mounted"
  fi
}

cleanup_update_mount() {
  if [ "$UPDATE_MOUNTED" = 1 ]; then
    umount -R /mnt 2>/dev/null || true
    UPDATE_MOUNTED=0
  fi
}

copy_proxy_data() {
  if [ "${PROXY_DATA:-no}" != copy ]; then
    return 0
  fi
  local dest=/mnt/persist/var/lib/hearth-proxy
  local copied=0 file
  [ -d "$PROXY_SOURCE" ] ||
    die "missing $PROXY_SOURCE; import a proxy provider on this host first"
  mkdir -p "$dest"
  chown root:root "$dest"
  chmod 0700 "$dest"
  for file in sources.yaml providers.yaml; do
    if [ -f "$PROXY_SOURCE/$file" ]; then
      install -m 0600 -o root -g root "$PROXY_SOURCE/$file" "$dest/$file"
      copied=1
    fi
  done
  [ "$copied" = 1 ] ||
    die "no sources.yaml or providers.yaml in $PROXY_SOURCE; import a proxy provider first"
  if [ -e "$PROXY_SOURCE/disabled" ]; then
    install -m 0600 -o root -g root "$PROXY_SOURCE/disabled" "$dest/disabled"
  else
    rm -f "$dest/disabled"
  fi
  # Generated config.yaml, nodes.yaml, subscription caches and logs are not
  # copied; the target service renders them from the private sources on boot.
  log "Copied private proxy sources (contents are not printed)"
}

copy_software() {
  if [ "${SOFTWARE:-no}" != yes ]; then
    return 0
  fi
  log "Building and copying the user software profile"
  local -a software_paths
  mapfile -t software_paths < <(
    sudo -u wallyhao -- env HOME=/home/wallyhao "$REPO/scripts/yggdrasil" software-build
  )
  [ "${#software_paths[@]}" -gt 0 ] || die "the software build produced no store paths"
  nix --extra-experimental-features 'nix-command flakes' copy --no-check-sigs \
    --to 'local?root=/mnt' "${software_paths[@]}"
}

install_system() {
  need_root
  preflight
  [ -s "$PASSWORD_FILE" ] ||
    die "missing $PASSWORD_FILE; create it with: printf '\"%s\"\\n' \"\$(mkpasswd -m sha-512)\" > $PASSWORD_FILE && chmod 600 $PASSWORD_FILE"

  # Build before touching the disk so a bad evaluation fails safely.
  log "Building the mjolnir disk layout and system"
  DISKO=$(nix --extra-experimental-features 'nix-command flakes' build --no-link \
    --print-out-paths --no-update-lock-file \
    "path:$REPO#nixosConfigurations.$HOST.config.system.build.diskoScript")
  SYSTEM=$(nix --extra-experimental-features 'nix-command flakes' build --no-link \
    --print-out-paths --no-update-lock-file \
    "path:$REPO#nixosConfigurations.$HOST.config.system.build.toplevel")
  [ -x "$DISKO" ] || die "the disko script did not build"
  [ -x "$SYSTEM/init" ] || die "the system toplevel did not build"

  unmount_target

  log "Target: $TARGET_REAL"
  lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN,MOUNTPOINTS "$TARGET_REAL"
  log "Everything on this disk, including the current Folio system, is destroyed."
  confirm_destroy "erase $TARGET_REAL and install $HOST"

  log "Partitioning $TARGET_REAL"
  "$DISKO"

  local path
  for path in /mnt /mnt/boot /mnt/nix /mnt/persist; do
    mountpoint -q "$path" || die "$path is not mounted after disko"
    findmnt -no SOURCE,TARGET --target "$path"
  done

  log "Installing $HOST"
  nixos-install --root /mnt --system "$SYSTEM" --no-root-passwd --no-channel-copy

  log "Restoring Workspace into @persist"
  mkdir -p "$TARGET_HOME"
  rsync -aHAX --numeric-ids --info=progress2 -- \
    "$BACKUP_DIR/Workspace/" "$TARGET_HOME/Workspace/"

  sync_repository

  chown -R "$HOME_UID:$HOME_GID" "$TARGET_HOME/Workspace"

  copy_proxy_data
  copy_software

  sync
  log "Unmounting the target"
  local attempt
  for attempt in 1 2 3; do
    if umount -R /mnt; then
      break
    fi
    if [ "$attempt" -eq 3 ]; then
      die "could not unmount /mnt"
    fi
    sleep 2
  done

  log "Installed $HOST on $TARGET_REAL and restored Workspace"
  cat <<EOF
Remove the USB SSD and attach it to the desktop. Select the USB's EMBER_EFI
entry in the firmware boot menu. Log in as wallyhao with the password whose
hash is in users/wallyhao/bootstrap-password.local.nix, then run:

  cd ~/Workspace/$REPO_NAME
  just apps

The verified Folio Workspace backup remains at:
  $BACKUP_DIR
EOF
}

update_system() {
  need_root
  require_target
  confirm_host_disk

  local label1 label2
  label1=$(lsblk -no LABEL "$TARGET_PART1" | tr -d ' ')
  label2=$(lsblk -no LABEL "$TARGET_PART2" | tr -d ' ')
  [ "$label1" = EMBER_EFI ] && [ "$label2" = EMBER_SYSTEM ] ||
    die "refusing: $TARGET_REAL is not an installed Yggdrasil disk (labels: ${label1:-none}/${label2:-none})"
  [ -s "$PASSWORD_FILE" ] ||
    die "missing $PASSWORD_FILE; the target repository is private and must contain it"

  log "Building $HOST from the current checkout"
  SYSTEM=$(nix --extra-experimental-features 'nix-command flakes' build --no-link \
    --print-out-paths --no-update-lock-file \
    "path:$REPO#nixosConfigurations.$HOST.config.system.build.toplevel")
  [ -x "$SYSTEM/init" ] || die "the system toplevel did not build"

  unmount_target

  [ -d /mnt ] || mkdir -p /mnt
  if mountpoint -q /mnt; then
    die "/mnt is already mounted; unmount it and retry"
  fi

  trap cleanup_update_mount EXIT
  log "Mounting the installed target"
  mount -t tmpfs -o size=2G,mode=755 tmpfs /mnt
  UPDATE_MOUNTED=1
  mkdir -p /mnt/boot /mnt/nix /mnt/persist
  mount "$TARGET_PART1" /mnt/boot -t vfat -o umask=0077,noatime
  mount "$TARGET_PART2" /mnt/nix -t btrfs -o noatime,compress=zstd:1,nodiscard,subvol=@nix
  mount "$TARGET_PART2" /mnt/persist -t btrfs -o noatime,compress=zstd:1,nodiscard,subvol=@persist

  local path
  for path in /mnt /mnt/boot /mnt/nix /mnt/persist; do
    mountpoint -q "$path" || die "$path is not mounted"
    findmnt -no SOURCE,TARGET --target "$path"
  done

  sync_repository

  log "Installing the new generation"
  nixos-install --root /mnt --system "$SYSTEM" --no-root-passwd --no-channel-copy
  log "Target system: $(readlink /mnt/nix/var/nix/profiles/system)"

  copy_proxy_data
  copy_software

  sync
  log "Unmounting the target"
  local attempt
  for attempt in 1 2 3; do
    if umount -R /mnt; then
      UPDATE_MOUNTED=0
      break
    fi
    if [ "$attempt" -eq 3 ]; then
      die "could not unmount /mnt"
    fi
    sleep 2
  done
  trap - EXIT

  log "Updated $HOST on $TARGET_REAL; /persist data and old generations are intact"
  cat <<EOF
Boot the USB on the desktop and log in as wallyhao. Reconcile the user
software profile against the updated repository with:

  cd ~/Workspace/$REPO_NAME
  just apps
EOF
}

full_install() {
  need_root
  require_target
  confirm_host_disk
  detect_source_home

  log "Target: $TARGET_REAL"
  lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN,MOUNTPOINTS "$TARGET_REAL"
  log "Backup source: $SOURCE_HOME/Workspace -> $BACKUP_DIR"
  log "This run backs up Workspace first, then destroys this disk and installs $HOST."
  confirm_destroy "back up Workspace, erase $TARGET_REAL and install $HOST"
  # The single confirmation above covers the install phase's own prompt.
  export FORCE=yes

  backup
  install_system
}

case ${1:-all} in
  all) full_install ;;
  update) update_system ;;
  backup) backup ;;
  verify) verify_backup ;;
  check) preflight ;;
  install) install_system ;;
  *) usage; exit 2 ;;
esac
