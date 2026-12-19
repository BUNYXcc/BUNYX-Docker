#!/usr/bin/env bash
# Use the built image's exact Lua files with a stub engine and synthetic IDs.
set -euo pipefail
umask 077
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
docker run --rm --network none --entrypoint tar "${1:-bunyx-palworld-trial:local}" \
  -cf - palladium.sh ue4ss/Mods | tar -xf -
grep -qx 'Palladium : 1' ue4ss/Mods/mods.txt
test ! -e ue4ss/Mods/AdminCommands/Scripts
for bad in malformed 00000000000000000000000000000000; do
  if (export PALWORLD_PALLADIUM_ADMINS=$bad; source ./palladium.sh); then
    echo "Invalid admin accepted" >&2
    exit 1
  fi
done
export PALWORLD_PALLADIUM_ADMINS=
source ./palladium.sh
if grep -q '^allow' ue4ss/Mods/Palladium/mods/Palladium/permissions.config; then
  echo "Unexpected default grants" >&2
  exit 1
fi
export PALWORLD_PALLADIUM_ADMINS=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
source ./palladium.sh
lua5.4 "$here/test.lua"
mode=${2:-baseline}
if [[ $mode == give ]]; then
  grep -qx 'allow = palgift.give' ue4ss/Mods/Palladium/mods/Palladium/permissions.config
fi
unset PALGIFT_TRACE
lua5.4 "$here/test-bootstrap.lua" "$mode"
if [[ $mode == give ]]; then
  for stage in player capacity inventory fname request; do
    : > "$PAL_ROOT/logs/palgift.log"
    : > "$PAL_ROOT/logs/bridge-events.jsonl"
    : > "$PAL_ROOT/logs/xp.log"
    PALGIFT_TRACE=$stage lua5.4 "$here/test-bootstrap.lua" give
  done
fi
