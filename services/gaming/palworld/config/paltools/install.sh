#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# Trial image only. Keep the upstream bridge guest-only, including raw actions.
set -eu
sed -i '2i [[ ${PALTOOLS_TRIAL:-} == true ]] || { echo "PalTools requires trial.sh" >\&2; exit 1; }' init.sh
test "$(grep -c "^  ids=" palladium.sh)" = 1
sed -i 's/^  ids=.*/  ids=/' palladium.sh
sed -i "s/Palladium grants disabled. No administrator IDs configured./Raw Palladium grants disabled. PalTools enforces its own allowlist./" palladium.sh
cd ue4ss/Mods
cp -r /config/paltools PalTools
cp Bunyx/mod.lua PalTools/xp.lua
chmod -R a+rX PalTools
mkdir -p Palladium/mods/PalTools/generated
printf 'PalTools\n' > Palladium/mods.list
main=Palladium/Scripts/main.lua
test "$(grep -c '^-- ── probe ' "$main")" = 1
sed -i '/^-- ── probe /i -- BUNYX PalTools trial modification 2026-12-18 (AGPL-3.0-only)\npackage.preload["paltools.online"] = function() return present end\ndofile(os.getenv("PALLADIUM_MODS_DIR") .. "/PalTools/owned.lua")(CAPS, IMPL, world_pals, member, guid_hex, write_stats, stat_value, find_player_state)' "$main"
# Retain the tested proximity checks. Only this target changes the XP bound.
test "$(grep -c 'amount > 100000' PalTools/xp.lua)" = 1
sed -i 's/amount > 100000/amount > 2147483647/;s/1-100000>/1-2147483647>/' PalTools/xp.lua
# Only the owner bypasses the framework throttle for module commands.
framework=Palladium/Scripts/framework.lua
test "$(grep -c '^            if now - .*COMMAND_COOLDOWN_S' "$framework")" = 1
sed -i '/^            if now - .*COMMAND_COOLDOWN_S/s/if now/if who ~= (os.getenv("PALWORLD_PALLADIUM_ADMINS") or ""):upper() and now/' "$framework"
# Reuse the off-thread bridge tick, without exposing the native action queue.
test "$(grep -c 'guard("mod dispatch", framework.drain)' "$main")" = 1
sed -i '/guard("mod dispatch", framework.drain)/a\        do local pt = framework.mods.PalTools; if pt and pt.ok and pt.mod.poll then guard("PalTools poll", pt.mod.poll, pt.pal) end end' "$main"
