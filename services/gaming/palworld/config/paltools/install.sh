#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# Trial image only. Keep the upstream bridge guest-only, including raw actions.
set -eu
sed -i '2i [[ ${PALTOOLS_TRIAL:-} == true ]] || { echo "PalTools requires trial.sh" >\&2; exit 1; }' init.sh
test "$(grep -c "^  ids=" palladium.sh)" = 1
sed -i 's/^  ids=.*/  ids=/' palladium.sh
sed -i "s/Palladium grants disabled. No administrator IDs configured./Raw Palladium grants disabled. PalTools enforces its own allowlist./" palladium.sh
cat >> palladium.sh <<'MARKER'
test "$?" = 0 || exit 1
(umask 077; printf '%s shell.prepared\n' "$(date +%s)" >> "$PAL_ROOT/logs/paltools-startup.log") || exit 1
MARKER
cd ue4ss/Mods
cp -r /config/paltools PalTools
cp Bunyx/mod.lua PalTools/xp.lua
chmod -R a+rX PalTools
mkdir -p Palladium/mods/PalTools/generated
printf 'PalTools\n' > Palladium/mods.list
python3 -B PalTools/patch.py
# Retain the tested proximity checks. Only this target changes the XP bound.
test "$(grep -c 'amount > 100000' PalTools/xp.lua)" = 1
sed -i 's/amount > 100000/amount > 2147483647/;s/1-100000>/1-2147483647>/' PalTools/xp.lua
