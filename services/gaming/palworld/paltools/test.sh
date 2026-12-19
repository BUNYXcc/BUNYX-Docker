#!/usr/bin/env bash
set -euo pipefail
umask 077
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
docker run --rm --network none --entrypoint tar "${1:-bunyx-palworld-trial:local}" \
  -cf - palladium.sh init.sh ue4ss/Mods | tar -xf -
grep -qx 'PalTools' ue4ss/Mods/Palladium/mods.list
grep -q 'PalTools requires trial.sh' init.sh
export PALTOOLS_TRIAL=true
admin=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
export PALWORLD_PALLADIUM_ADMINS="$admin" PALTOOLS_DISABLED=time PALTOOLS_BRIDGE=/bridge
source ./palladium.sh
! grep -q '^allow' ue4ss/Mods/Palladium/mods/Palladium/permissions.config || exit 1
lua5.4 "$here/test.lua"
lua5.4 "$here/test-pals.lua"
