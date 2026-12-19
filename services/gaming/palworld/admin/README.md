# Palworld administrator commands

Use in-game chat on an unmodified client. For a trusted administrator enter `/AdminPassword <admin-password>` as a slash command. Substitute the secret locally, never in ordinary chat or screenshots. A keyboard-capable PC admin can manage a session with Xbox players. Console chat input, filtering, platform IDs and command delivery need separate testing.

## Built-in commands

[Pocketpair's command list](https://docs.palworldgame.com/settings-and-operation/commands) uses SteamID for some targets. Check `/ShowPlayers` first. Do not substitute a gamertag or assume those commands accept every Xbox identifier. Angle brackets denote required values and square brackets optional ones.

| Command | Effect |
| --- | --- |
| `/AdminPassword <password>` | Authenticate the current player |
| `/Info`, `/ShowPlayers` | Inspect the server or connected players |
| `/Save` | Write the world to disk |
| `/Broadcast <message>` | Notify everyone |
| `/Shutdown [seconds] [message]` | Schedule shutdown, for example `/Shutdown 60 Maintenance` |
| `/DoExit` | Force exit with possible loss of changes |
| `/KickPlayer <SteamID>` | Disconnect a player |
| `/BanPlayer <SteamID>`, `/UnBanPlayer <SteamID>` | Apply or remove a game ban |
| `/TeleportToPlayer <SteamID>`, `/TeleportToMe <SteamID>` | Visit a player or bring them to you |
| `/ToggleSpectate` | Toggle spectator mode |
| `/DestroyPlayerBuilding <PlayerUID or UserId>` | Destroy the owner's buildings. Back up and double-check identity first. |

Docker can restart a server after an in-game shutdown. Use Compose stop for maintenance.

## AdminCommands mode only

Test only after the [native loader checks](../troubleshooting/README.md) succeed. AdminCommands was absent from the reported crash. Its command effects on 1.1.0.106683 and Xbox input remain unverified.

The pinned [handler](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/libs/handler.lua) and [guide](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/GUIDES.md) use `!` chat commands. They may be visible to others. The mod checks the controller admin flag or its own UID list. This build removes the sample bypass UID and disables chat and command logging in the mod. Never pass credentials with `!`. Only `!help`, `!time` and `!unstuck` should work without admin privileges.

Start with an empty inventory slot and room for a Pal. Run one line at a time on a test world. Replace Alex with a connected player's exact unambiguous name. Check the recipient before granting more.

```text
!giveme Wood:10 Stone:10
!give Alex Katana:1 PalSphere_Mega:10
!giveme Baked_Berries:10 Shield_SF:1
!spawn NegativeKoala 10
!catch SheepBall 5
!catch KingAlpaca_Ice 15
!exp 100
!exp Alex 100
```

The [item table](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/enums/itemdata.lua) maps these IDs to Wood, Stone, Katana, Mega Sphere, Baked Berries and Advanced Shield respectively. The [Pal table](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/enums/paldata.lua) maps NegativeKoala to Depresso, SheepBall to Lamball and KingAlpaca_Ice to Kingpaca Cryst. Preserve case. These are mod lookup keys, not guaranteed current game assets. `!spawn` creates a wild encounter. `!catch` attempts capture for the issuing admin. No direct grant to another player's party is documented.

| Command | Effect |
| --- | --- |
| `!giveme <ID>:<count> [ID:count ...]` | Give yourself one or several stacks |
| `!give <player> <ID>:<count> [ID:count ...]` | Grant items to another player. A single stack without a name targets self. Use `!giveme` for multiple self grants. |
| `!exp [player] <amount>`, `!giveexp <amount>` | Grant XP. The alias targets self only. |
| `!spawn <PalID> <level> [true] [x,y,z]`, `!catch <PalID> <level> [true] [x,y,z]` | Spawn or acquire a Pal. Optional true requests shiny, for example `!spawn NegativeKoala 10 true`. |
| `!spawnboss [name]` | List configured bosses or spawn one |
| `!announce <message>`, `!settime <hour>` | Broadcast or set the hour from 0 to 23 |
| `!getpos [player]`, `!goto <player>`, `!goto <x> <y> <z>` | Read coordinates or teleport |
| `!bring <player>`, `!bringall` | Move one or all other players to you |
| `!freeze <player>`, `!unfreeze <player>` | Restrict or restore movement |
| `!fly enable`, `!fly disable`, `!god on`, `!god off` | Toggle your flight or invincibility |
| `!kick <player> [reason]`, `!slay <player>` | Disconnect or kill the target |
| `!ban <player> [reason]`, `!unban <UID>` | Manage the separate mod ban list. Disabling the mod removes enforcement. |
| `!destroybase <x,y,z>`, `!destroynearestbase` | Destroy a base near coordinates or the nearest base |
| `!admingun on`, `!admingun off` | Shooting a Palbox in this mode destroys its base. Disable immediately after use. |
| `!help`, `!time`, `!unstuck` | Player help, current time or recovery from a stuck position |

Save and take an offline backup before destructive actions. If a command fails, check auth, build compatibility and loader logs before retrying to avoid duplicate grants.
