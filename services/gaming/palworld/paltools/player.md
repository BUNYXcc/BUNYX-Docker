# Player and world commands

These handlers are **isolated trial only**. BUNYX-01 Xbox testing covers the original item grant, wild spawn and XP paths. It does **not** confirm manual consumption, healing, god mode, teleportation or the clock call. Test each enabled command separately on disposable data with an unmodified Xbox. Only the owner can issue commands. Target any online player. Replace `@me` with `@Name` for another recipient.

| Example | Expected effect | Acceptance check |
| --- | --- | --- |
| `!tech.points @me 2` | Request two Advanced Technical Manuals (`TechnologyBook_G1`). | Record inventory and both point balances. Consume one manual from Xbox inventory. Expect +1 regular point and one remaining book. |
| `!tech.ancient @Name 1` | Request an Ancient Technical Manual (`AncientTechnologyBook_G1`). | Have the recipient consume it. Expect +1 ancient point and no change for the sender. |
| `!tech.unlock @me HandTorch spend` | Request an eligible recipe through the character’s own technology data. The last token explicitly confirms potential point spending. | Verify the exact row first. Test denied, unknown, already unlocked and eligible recipes. Compare both balances and persistence. |
| `!heal @me` | Ask Palladium to fill available HP, hunger and shield. | Compare each bar before and after. Verify no change to a nearby bystander. |
| `!god @me on`, `!god @me off` | Enable or remove Palladium's defense boost and periodic HP and hunger refill. | Record baseline defense, take small controlled hits, reconnect, turn off and check normal defense and damage return. |
| `!tp @Name` | Bring another player near the caller. | Stand on open, flat ground away from hazards. Confirm arrival on both clients, then test a missing recipient and self-target rejection. |
| `!time 14` | Ask the world clock for hour 14. Affects every player. | Compare the clock on two clients and check the day counter. Reject 24, negative and fractional hours. |

## Operational limits

- Use 1–9999 manuals per item operation. Manual delivery uses Palladium's item grant. The recipient must consume the books. Books are transferable. Treat unrestricted item grants as equivalent access to consumable rewards. Test at capacity and with no free slots, inspect dropped items and partial grants, and verify actual quantities before retrying. A disconnect can prevent delivery confirmation. Never automatically retry an uncertain grant.
- God mode can still lose to lethal damage between ticks. Stamina and Xbox movement remain client-controlled. Palladium holds effects by player ID and can reapply them after reconnect and process restart while its local data survives. PalTools tracks its own successful enables in Palladium tags. An unmatched `off` could zero defense, so the handler refuses it. Keep other god-mode providers disabled. Always turn it off and verify defense before disabling the module or recreating the container. If a write fails, state is inconsistent or defense doesn't recover, stop the trial and restore a clean snapshot. Discard the trial's separate Palladium state with it.
- Teleport placement can miss or put the target in danger. Use consenting trial participants only. Avoid mounts, combat and confined interiors. No arbitrary coordinate or offline moves.
- The time handler schedules one guarded game-thread operation. A successful call only acknowledges the request. Lua error handling cannot recover a native engine fault. Check UDP responsiveness, save, restart and inspect the world before any further tests.

## Evidence and deferred work

- `argseby/Palladium@2cdd24f` (4.27.6), `mods/Palladium/Scripts/main.lua` and `generated/capabilities.lua` define `player.give_item`, `player.heal`, `player.set_immortal` and `player.teleport`. The item IDs are in `packages/shared/game-data/items.json`. PalDB's English **Advanced Technical Manual** and **Ancient Technical Manual** entries list one respective point per use. Verify on the pinned game build.
- `dkoz/AdminCommands@22ffb39`, `AdminCommands/Scripts/modules/server.lua`, `handleSetTime` documents the precedent for `PalTimeManager:SetGameTime_FixDay`. This handler installs no dkoz code or additional hook.
- The SDK snapshot referenced in [architecture](architecture.md) declares `APalPlayerState:GetTechnologyData`, `OwnerPlayerUId`, the recipe row list, denied and eligibility checks and `RequestUnlockRecipeTechnology`. The handler uses the exact row returned by the runtime after checking ownership. A request may fail on a dedicated server. It never forces a free unlock. Check the target's balance before using it for another player.
- Direct point additions and `UnlockOneTechnology` appear on `UPalCheatManager`. That does not prove an active, correctly scoped server manager. Raw point writes cannot establish replication or persistence. The two manuals are the indirect fallback.
- `!repair` and `!weather` remain unavailable. The SDK has a debug equipment RPC and a repair-bench transaction requiring real slot IDs and materials. No safe equipment-wide operation or supported world-weather setter was established.
- `!fly` remains unregistered. Palladium's `player.set_flying` implementation documents a client companion requirement for free flight. Mount takeoff and spectating do not establish support for free flight.
