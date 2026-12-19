-- Run in the disposable fixture prepared by test.sh, never on a game server.
local mods, root = os.getenv("PALLADIUM_MODS_DIR"), os.getenv("PAL_ROOT")
package.path = mods .. "/Palladium/Scripts/?.lua;" .. package.path
local framework, store = require("framework"), require("store")
local collections = require("collections")
local function home(name) return mods .. "/Palladium/mods/" .. name end
collections.init({root = root, info = print, home_for = home})
collections.home("bridge", home("Palladium"))
local permissions = require("permissions").new(collections)
local admin, guest = string.rep("A", 32), string.rep("B", 32)
local requests, replies = {}, {}
framework.init({
    root = root, mods_dir = mods, agent = "Palladium", home_for = home,
    collections = collections, store = store, info = print, permissions = permissions,
    capabilities = require("generated/capabilities").actions,
    json_string = function(text) return string.format("%q", text) end,
    event_types = {["player.chat"] = true},
    call = function(action, target, params, report)
        if action == "player.message" then
            replies[#replies+1] = params.text
        else
            requests[#requests+1] = {action, target, params}
        end
        report(true, nil, {})
    end,
})
framework.load()
for _, name in ipairs({"AdminCommands", "Bunyx"}) do
    assert(framework.mods[name].ok, name .. " failed to load")
end
local clock = os.time()
os.time = function() clock = clock + 5; return clock end
local function chat(id, text)
    framework.chat({subject = {kind = "player", id = id}, data = {message = text}})
end
local scheduled = 0
function ExecuteInGameThread(callback) scheduled = scheduled + 1; callback() end
local valid = function() return true end
local pawn = {IsValid = valid, GetWorld = function() return {IsValid = valid} end,
    K2_GetActorLocation = function() return {X = 0, Y = 0, Z = 0} end}
local function state(word)
    return {IsValid = valid, PlayerUId = {A = word, B = word, C = word, D = word},
        GetPlayerController = function() return {IsValid = valid, Pawn = pawn} end}
end
local players = {state(0xaaaaaaaa)}
function FindAllOf() return players end
function StaticFindObject()
    return {IsValid = valid, GiveExpToAroundPlayerCharacter = function(_, _, _, radius, amount)
        requests[#requests+1] = {"xp", radius, amount}
    end}
end
local commands = {"!give @me Wood 1", "!pal.spawn @me SheepBall 1", "!xp @me 100"}
for _, text in ipairs(commands) do chat(guest, text) end
assert(#requests == 0 and scheduled == 0 and #replies == 3)
assert(not permissions:resolve(admin, "permission.grant"))
assert(not permissions:resolve(admin, "admincommands.slay"))
for _, text in ipairs(commands) do chat(admin, text) end
assert(requests[1][1] == "player.give_item" and requests[1][2] == admin and requests[1][3].item == "Wood")
assert(requests[2][1] == "pal.spawn" and requests[2][2] == admin and requests[2][3].species == "SheepBall")
assert(requests[3][1] == "xp" and requests[3][2] == 100 and requests[3][3] == 100)
players[2] = state(0xbbbbbbbb)
chat(admin, "!xp @me 100")
assert(#requests == 3 and replies[#replies]:match("away"))
print("Palladium permissions, grant dispatch and XP proximity checks passed")
