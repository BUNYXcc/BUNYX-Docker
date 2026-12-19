# SPDX-License-Identifier: AGPL-3.0-only
"""Patch only the pinned trial scripts. Refuse drift before installing the entrypoint."""
from hashlib import sha256
from pathlib import Path

scripts = Path("Palladium/Scripts")
entry = scripts / "main.lua"
framework = scripts / "framework.lua"


def pinned(path, digest):
    data = path.read_bytes()
    if sha256(data).hexdigest() != digest:
        raise SystemExit(f"Unexpected Palladium 4.27.6 script: {path}")
    return data.decode()


def replace(text, old, new):
    if text.count(old) != 1:
        raise SystemExit("Unexpected patch anchor: " + old)
    return text.replace(old, new)


main = pinned(entry, "635cec975076e15fc51decd2bf2722347de161c3a9dccbe07abe21d5e11136d7")
fw = pinned(framework, "de6bff0662f830b78df93a3c2db048db5b33036ca19f6707bab247071bc604fb")
# Keep the upstream chunk below Lua's 200-local ceiling.
boot = 'package.loaded["paltools.startup"]'
notice = "-- BUNYX PalTools trial modification 2026-12-18 (AGPL-3.0-only)\n"
for anchor, before in [
    ('local CAPS = require', 'mark("dependencies.loading")'),
    ('local MODS_DIR,', 'mark("dependencies.ready")'),
    ('-- ── probe ', 'adapters(CAPS, IMPL, present, world_pals, member, guid_hex, write_stats, stat_value, find_player_state)'),
    ('guard("event file init"', 'mark("bridge.initializing")'),
    ('framework.init({', 'mark("framework.initializing")'),
    ('guard("mod loading"', 'mark("modules.loading")'),
    ('guard("mod registry snapshot"', 'registered(framework.mods.PalTools)'),
    ('if type(LoopAsync) == "function" then', 'mark(type(LoopAsync) == "function" and "dispatch.scheduling" or "dispatch.unavailable")'),
]:
    main = replace(main, anchor, f"{boot}.{before}\n{anchor}")
main = replace(main, 'guard("mod dispatch", framework.drain)',
               f'guard("mod dispatch", framework.drain)\n        {boot}.poll(framework.mods.PalTools)')
main = replace(main, 'local ok, err = pcall(fn, ...)', f'local ok, err = {boot}.protect(what, fn, ...)')
main = replace(main, 'local ok = pcall(RegisterHook, target, function(...)',
               f'local ok = {boot}.protect("hook.register " .. target, RegisterHook, target, function(...)')
main = replace(main, 'local function announce_hook(event_type, target, ok)',
               f'local function announce_hook(event_type, target, ok)\n'
               f'    if event_type == "player.chat" then {boot}.mark(ok and "chat.registered" or "chat.unavailable") end')
fw = replace(fw, 'function framework.chat(event)',
             f'function framework.chat(event)\n    {boot}.once("chat.received")')
fw = replace(fw, 'loadfile(path, "t", sandbox())', f'{boot}.sandboxed(path, sandbox())')
fw = replace(fw, 'local ran, result = pcall(chunk)', f'local ran, result = {boot}.protect("module.init", chunk)')
fw = replace(fw, 'local ok, err = pcall(command.run,',
             f'{boot}.once("command.dispatch")\n            local ok, err = {boot}.protect("command", command.run,')
# Only the owner bypasses the module throttle. Leave the raw capability path unchanged.
fw = replace(fw, '            if now - (last_command[who]',
             '            if who ~= (os.getenv("PALWORLD_PALLADIUM_ADMINS") or ""):upper() and now - (last_command[who]')
(scripts / "palladium.lua").write_text(notice + main)
framework.write_text(notice + fw)
entry.write_bytes(Path("PalTools/startup.lua").read_bytes())
