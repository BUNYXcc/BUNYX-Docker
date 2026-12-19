# Owned Pals in an isolated trial

**Experimental, no live verification.** The Xbox result for `!pal.spawn` covers wild spawns only. Use a disposable trial and a verified backup. The owner can omit `@me` or select any online target by unique `@Name` or `@PlayerUId`. Other players cannot use these commands. The target must own the selected Pal. No offline edits or direct Palbox writes.

## Capture trial

1. Leave a free, unlocked Palbox slot and an empty party slot. Record party and box contents. Stand in open space. Start with `!pg Lamball 5` or `!pal.give @me SheepBall 5`. For a wild spawn use `!ps SheepBall 5`. One request may create one wild Pal followed by one server capture attempt. The Palladium manifest accepts levels 1–100. The game may impose a lower effective level.
2. Check **both** party and storage for exactly one new owned Lamball. Summon it, check the level and owner, save, reconnect and restart. Confirm the same Pal is present once. Repeat with a second online target away from other players. Check both inventories, capture rewards, party XP and remaining wild actors.
3. Test denials with full or locked storage, a missing target, level 0, an unlisted species and a simultaneous request for the same target. One capture can be in flight per recipient. After verifying the first result, intentionally repeat the same grant and expect one more Pal. Repeat with target disconnect or the last slot filled during the 1.5-second delay. No capture should be attempted when the second check fails. Stop on any hang, duplicate, incorrect recipient, unexplained inventory change or failed persistence. Discard the trial if state is uncertain.

The pinned [species catalog](catalog/pal.md) contains 338 records marked normal. The capture selector accepts 322, including ordinary elemental variants. It excludes bosses, gym, raid, predator and summon records plus 16 scripted quest, police, tower, oil rig and Yakushima boss actors marked normal upstream. Their dedicated encounter roles lack a verified owned-party lifecycle. Eligibility only means the ID passes validation. It does not establish successful capture on this build. Use `!sp lamball` for IDs when a display name is ambiguous.

The adapter requires a live pawn and checks personal storage ownership, an empty slot and its lock twice. This is a conservative capacity check, **no slot reservation**. The server decides the destination. It uses the spawned handle's nonzero instance GUID, then looks for exactly one matching loaded actor of the requested species and level with confirmed zero owner and capturable status. Palladium can resolve a spawn by proximity when the handle is blind. This adapter refuses that fallback. If the ID is unavailable immediately, or the actor has not initialized after the delay, a wild Pal may remain. There is no automatic cleanup or retry. The engine capture function returns void. A request message cannot confirm delivery. Never retry until the trial state is reconciled.

## Browsing loaded owned Pals

Summon the Pal first. `!pal.list @me` shows one entry. `!pal.list @me 2` selects the second. Replace `ABCDEF123456` below with the displayed 12 hexadecimal characters or a full 32-character instance GUID. The edit rechecks uniqueness and current ownership on the game thread. A prefix shared with any other loaded actor is rejected. The target player ID, species and Pal instance ID serve different purposes.

Inspect the selected individual before and after each change. A question mark means the adapter could not retrieve a value. Numbers reflect the underlying fields, without a client stat formula.

| Example | Live read requested |
| --- | --- |
| `!pal.inspect ABCDEF123456` | Species ID, level, XP, gender, rare flag and raw condensation rank |
| `!pal.inspect ABCDEF123456 2` | HP, melee, shot and defense IVs, followed by HP, attack, defense and work enhancements |
| `!pal.inspect @Name ABCDEF123456 3` | Raw HP, stomach fullness and capacity, sanity, raw craft speed |
| `!pal.inspect ABCDEF123456 4` | Passive IDs and equipped active skills from the live enum, with numeric fallback |

This is a loaded-world scan. A summoned party member or a loaded base worker with matching ownership can appear. Recalled party members, unloaded workers and stored Pals can be absent. `GetPalStorage` establishes a recipient's empty slot for capture. It does not prove reliable full Palbox enumeration, global or guild ownership, party membership or base assignment. No party, Palbox or base roster is inferred. For base data see [base administration](base.md).

## Editing one individual

Successful changes report observed before and after values. Editing never creates another Pal. The optional dashboard can request a list or inspection. Test edits in chat until their effects are verified on Xbox.

| Example | Trial semantics and checks |
| --- | --- |
| `!pal.edit @me ABCDEF123456 level 10` | Assign level 1–100. Verify after gaining XP. This does not reconcile XP or learned moves. |
| `!pal.edit @me ABCDEF123456 hp 90` | Set one IV from 0 to 100. Choose `hp`, `melee`, `shot` or `defense`. Compare other fields before and after. |
| `!pal.edit ABCDEF123456 soulattack 5` | Set `soulattack` or `souldefense` enhancement rank 0–10. No soul spending or refund transaction. |
| `!pal.heal ABCDEF123456` | Request `FullRecoveryHP` on a living Pal. Require `IsHPFullRecovered` and compare raw HP. No resurrection. |
| `!pal.condense @me ABCDEF123456 2` | Set 0–4 stars as internal rank 1–5. Check partner skill, UI and subsequent condensation. Rank progress is untouched. |
| `!pal.passive @me ABCDEF123456 add CraftSpeed_up2` | Add Artisan. Use `remove` to reverse. Use the exact passive ID or unambiguous label such as `Artisan`. Require a matching `PalPassiveSkillChange_` implant in the [catalog](catalog/README.md). Refuse Lucky, duplicates, a fifth skill or removal of an absent skill. |
| `!pal.feed @me ABCDEF123456` | Fill to the observed maximum stomach value. Check the hunger bar and normal decay. |
| `!pal.sanity @me ABCDEF123456` | Restore the observed maximum sanity, capped at 100. Check the worker after reassignment. |
| `!pal.work @me ABCDEF123456 speed 5` | Set the work-speed enhancement rank from 0 to 10. Compare timed batches with the same workstation. |
| `!pal.work @me ABCDEF123456 skill craft` | Attempt one bonus rank on an existing uncapped skill. Refuse any prior saved suitability bonus. Check the displayed change and work eligibility. |

Skill tokens follow the SDK enum order from 1 to 13. They are `fire`, `water`, `plant`, `power`, `craft`, `gather`, `wood`, `mine`, `oil`, `medicine`, `cool`, `transport` and `ranch`. The adapter checks the runtime enum name before writing. Verify each against a disposable Pal.

Test wrong owners, wild targets, recalled Pals, stale or ambiguous prefixes and invalid values before the successful edit. Repeat each positive case after recall, storage, save, reconnect and a full restart. Confirm unrelated party members and other players are unchanged. Read-back verifies live fields only. A failed read-back can follow a partial change. Roll back the trial instead of chaining more commands.

## Unsupported edits

- Only species and level are selected at grant time. The capture call returns no owned handle. Configure the resulting Pal separately after verifying ownership. No automatic preset application or chained mutations.
- Species replacement, gender, Alpha and Lucky changes lack a verified way to reconcile the character class, breeding state, scale, encounter flags and rare passive. A rare flag alone cannot diagnose Alpha status. Nicknames have filtered and raw representations. No raw nickname readout or write bypasses the game's filtering.
- XP is read-only. No verified individual XP progression transaction was found. Equipped attacks are read from `EquipWaza`. The SDK's equip calls do not establish safe mastery, compatibility or replication checks. No active-skill writes.
- Palladium exposes attack, defense and work enhancement ranks. Its writable manifest lacks the HP enhancement rank. No direct HP assignment, arbitrary work speed multiplier or calculated combat ratings. The editor uses the game's recovery operation and existing work skills only.

## Evidence and limits

- [Pinned deployment and upstream sources](README.md#sources-and-licensing). Palladium `2cdd24f`, `Scripts/main.lua` supplies `world_pals`, `write_stats`, `stat_value`, the NPC spawn shape and the owner field used by `pal.inspect`. The trial adapter registers no raw Palladium actions and adds no capture hooks. Palladium documents a native fault from an achievement-counter hook.
- dkoz/AdminCommands `22ffb39`, `Scripts/modules/spawn.lua`, uses `PalCaptureSuccess` without checking capacity or confirming delivery. The mod itself is absent from this trial.
- The independent `skript023/Palworld-SDK` snapshot `16063fcf300da6cfc1e52c7555819382915229e9` declares the relevant signatures in `SDK/Pal_classes.hpp` under PalPlayerState, PalPlayerDataPalStorage, PalIndividualCharacterContainer, PalIndividualCharacterSlot, PalIndividualCharacterHandle, PalIndividualCharacterParameter and PalUtility. `SDK/Pal_structs.hpp` declares FPalInstanceID, FPalIndividualCharacterSaveParameter, EPalGenderType, EPalWazaID and EPalWorkSuitability. This is reference evidence only. Its game build and native Linux ABI match are unconfirmed. No SDK binary or headers ship with the mod.
- Each operation uses bounded input and a single loaded-character scan where needed. Large worlds can stall during scans. Monitor UDP responsiveness, CPU and memory before and after commands. A Lua error guard cannot recover a native fault.
- Run `lua5.4 paltools/test-pals.lua` from the service directory. Offline mocks cover identity, capacity, concurrent and intentional repeat grants, inspection pages, range checks, passive edits, health, work and selected read-backs. They cannot check native ABI, Xbox UI, save persistence or resource use.
