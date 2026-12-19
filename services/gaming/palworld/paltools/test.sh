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
for fault in none mailbox dependency policy adapter; do
  (
    export PALTOOLS_BRIDGE=
    if [[ $fault == mailbox ]]; then export PALTOOLS_BRIDGE=/bridge; fi
    if [[ $fault == policy ]]; then export PALWORLD_PALLADIUM_ADMINS=; fi
    source ./palladium.sh
    if [[ $fault == none ]]; then
      lua5.4 "$here/test-bootstrap.lua" patched
    else
      lua5.4 "$here/test-bootstrap.lua" patched "$fault"
    fi
  )
done
source ./palladium.sh
lua5.4 "$here/test.lua"
grep -q 'mailbox.ready' "$PAL_ROOT/logs/paltools-startup.log"
grep -q 'mailbox.polled' "$PAL_ROOT/logs/paltools-startup.log"
lua5.4 "$here/test-pals.lua"
