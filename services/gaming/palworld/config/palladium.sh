# Sourced by start.sh as steam, before changing the working directory.
# Keep the file bridge and the generated permissions out of the world mount.
export PAL_ROOT="$PWD/palladium-private"
export PALLADIUM_MODS_DIR="$PWD/ue4ss/Mods"
unset PALLADIUM_MODS_SOURCE
prepare_palladium() (
  set -eu
  umask 077
  mkdir -p "$PAL_ROOT/logs" "$PAL_ROOT/.state"
  : > "$PAL_ROOT/.state/bridge-actions.jsonl"
  : > "$PAL_ROOT/logs/bridge-events.jsonl"
  cd "$PALLADIUM_MODS_DIR/Palladium/mods/Palladium"
  printf '[groups guest]\nis_default = true\nweight = 0\ndeny = *\n' > permissions.config
  ids=${PALWORLD_PALLADIUM_ADMINS:-}
  if [[ -z $ids ]]; then
    echo 'Palladium grants disabled. No administrator IDs configured.'
    exit 0
  fi
  if [[ ! $ids =~ ^[0-9a-fA-F]{32}(,[0-9a-fA-F]{32})*$ ]]; then
    echo 'Expected comma-separated 32-hex Palladium player IDs.' >&2
    exit 1
  fi
  IFS=, read -ra admins <<< "${ids^^}"
  for id in "${admins[@]}"; do
    if [[ $id == 00000000000000000000000000000000 ]]; then
      echo 'Invalid all-zero player ID.' >&2
      exit 1
    fi
    printf '\n[players %s]\nallow = admincommands.give\nallow = pal.spawn\nallow = bunyx.xp\n' "$id" >> permissions.config
  done
)
prepare_palladium
