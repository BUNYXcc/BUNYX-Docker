-- Run through test.sh with the patched release and synthetic credentials.
local mods = os.getenv("PALLADIUM_MODS_DIR")
package.path = mods .. "/Palladium/Scripts/?.lua;" .. package.path
local framework = require("framework")
local admin, recipient, restricted = ("A"):rep(32), ("B"):rep(32), ("C"):rep(32)
local requests, replies = {}, {}
local original = framework.init
framework.init = function(host)
    host.call = function(action, id, params, done)
        if action == "player.message" then
            replies[#replies+1] = params.text
        else
            requests[#requests+1] = {action, id, params}
        end
        done(true, nil, {{"gained", params.count}, {"immortal", tostring(params.on)}})
    end
    original(host)
end
function RegisterHook() end
local tick
function LoopAsync(_, fn) tick = fn end
-- Exercise the actual polling code against a private fixture.
local open, remove, rename = io.open, os.remove, os.rename
local credential = ("a"):rep(64)
local function localfile(path)
    if path == "/run/secrets/paltools" then return os.getenv("PAL_ROOT") .. "/bridge.key" end
    return (path:gsub("^/bridge/",os.getenv("PAL_ROOT") .. "/")) end
io.open = function(path,mode) return open(localfile(path),mode) end
os.remove = function(path) return remove(localfile(path)) end
os.rename = function(a,b) return rename(localfile(a),localfile(b)) end
assert(io.open("/run/secrets/paltools","w")):write(credential, "\n"):close()
function ExecuteInGameThread(callback) callback() end
dofile(mods .. "/Palladium/Scripts/main.lua")
assert(#framework.order == 1 and framework.mods.PalTools.ok)
local online = require("paltools.online")
online[admin], online[recipient], online[restricted] = "Admin", "Alex", "Helper"
local clock = os.time()
os.time = function() return clock end
local function chat(id, text, expected)
    if id ~= admin then clock = clock + 3 end
    local n = #requests
    framework.chat({subject = {kind = "player", id = id}, data = {message = text}})
    if expected then assert(#requests == n + 1 and requests[#requests][1] == expected, text)
    else assert(#requests == n, text) end
    return replies[#replies]
end
for word in pairs(framework.mods.PalTools.mod.commands) do
    if word ~= "!help" then assert(chat(recipient, word .. " @me 1"):find("denied"), word) end
end
chat(admin, "!give_item @me Wood 1")
chat(admin, "!player.give_item @me Wood 1")
chat(admin, "!pal.set_stats @me 1")
chat(admin, "!give @me Wood 1000", "player.give_item")
assert(requests[1][2] == admin and requests[1][3].count == 1000)
chat(admin, "!give @Admin  Wood 1000", "player.give_item")
chat(admin, "!g Wood 1000", "player.give_item")
chat(admin, "!g Gold Coin 9999", "player.give_item")
assert(requests[#requests][3].item == "Money")
chat(admin, "!count Gold Coin", "player.count_item")
chat(admin, "!give @me Wood 10000")
chat(admin, "!give @me Wood -1")
chat(admin, "!give @me Wood 1.5")
chat(admin, "!give @me UnknownItem 1")
chat(admin, "!give @me AncientTechnologyBook_G1 1", "player.give_item")
chat(admin, "!give @Helper Wood 1", "player.give_item")
chat(admin, "!give @missing Wood 1")
online[restricted] = "ALEX"
chat(admin, "!give @Alex Wood 1")
online[restricted] = "Helper"
chat(admin, "!give @Alex Wood 1", "player.give_item")
assert(requests[#requests][2] == recipient)
chat(admin, "!pal.spawn @me SheepBall 50", "pal.spawn")
assert(requests[#requests][3].species == "SheepBall" and requests[#requests][3].level == 50)
chat(admin, "!pal.spawn @me SheepBall 101")
chat(admin, "!ps lamball 100", "pal.spawn")
assert(requests[#requests][3].species == "SheepBall")
chat(admin, "!pal.spawn @me SheepBall 1 rare")
chat(admin, "!pal.spawn @me Invalid 50")
chat(admin, "!tech.points @me 10", "player.give_item")
assert(requests[#requests][3].item == "TechnologyBook_G1")
chat(admin, "!tech.ancient @Alex 1", "player.give_item")
assert(requests[#requests][3].item == "AncientTechnologyBook_G1")
chat(admin, "!tech.points @me 10000")
chat(admin, "!heal @me", "player.heal")
chat(admin, "!god @me off")
chat(admin, "!god @me on", "player.set_immortal")
chat(admin, "!god @me on")
chat(admin, "!god @me off", "player.set_immortal")
assert(requests[#requests][3].on == false)
chat(admin, "!tp @me")
chat(admin, "!tp @Alex", "player.teleport")
assert(requests[#requests][3].to == admin)
assert(chat(admin, "!time 14"):find("denied"))
assert(chat(restricted, "!give @me Wood 10"):find("denied"))
assert(chat(restricted, "!help"):find("Owner"))
assert(chat(admin, "!sp lamball"):find("SheepBall"))
assert(chat(admin, "!search active roly"):find("Unique_SheepBall_Roll", 1, true))
assert(chat(admin, "!help pal 2"):find("!pal.", 1, true))
assert(chat(admin, "!help base"):find("!base.status", 1, true))
assert(chat(admin, "!base.status"):find("importer"))
local valid = function() return true end
local pawn = {IsValid = valid, GetWorld = function() return {IsValid = valid} end,
    K2_GetActorLocation = function() return {X = 0, Y = 0, Z = 0} end}
function FindAllOf()
    local a = 0xaaaaaaaa - 0x100000000
    return {{IsValid = valid, PlayerUId = {A=a,B=a,C=a,D=a},
        GetPlayerController = function() return {IsValid = valid, Pawn = pawn} end}}
end
function StaticFindObject()
    return {IsValid = valid, GiveExpToAroundPlayerCharacter = function(_, _, _, radius, amount)
        assert(radius == 100 and amount == 1000)
        requests[#requests+1] = {"xp"}
    end}
end
chat(admin, "!xp @me 1000", "xp")
chat(admin, "!xp 1000", "xp")
chat(admin, "!xp @me 2147483648")
chat(admin, "!xp @me 16777217")
chat(admin, "!xp @me secret-test")
local f = assert(io.open(os.getenv("PAL_ROOT") .. "/logs/paltools.log"))
local log = f:read("a")
assert(log:find("refused") and log:find("ack") and not log:find("secret"))
print("PalTools authorization, limits, dispatcher, audit and mocked grants passed")
local unlocked, allowed = 0, false
local row = {ToString = function() return "Demo" end}
local data = {
    GetRecipeTechnologyRowNameArray = function() return {row, GetArrayNum = function() return 1 end} end,
    IsDeniedTechnology = function() return false end,
    IsUnlockRecipeTechnology = function() return false end,
    IsUnlockableRecipeTechnology = function() return allowed end,
    RequestUnlockRecipeTechnology = function(_, name) assert(name == row) unlocked = unlocked + 1 end,
}
package.loaded["paltools.technology"] = function(id) assert(id == admin or id == recipient) return data end
chat(admin, "!tech.unlock @me Demo")
chat(admin, "!tech.unlock @Alex Demo spend")
chat(admin, "!tech.unlock @me Other spend")
chat(admin, "!tech.unlock @me Demo spend")
assert(unlocked == 0)
allowed = true
chat(admin, "!tech.unlock @me Demo spend")
assert(unlocked == 1)
print("Mock recipe eligibility and recipient checks passed")
local function send(owner, command, expected)
    local n = #requests
    local f = assert(io.open("/bridge/next.req","w"))
    f:write(credential, "\t", ("1"):rep(32), "\t",clock,"\t",owner,"\t",recipient,"\t",command)
    f:close()
    tick()
    assert(#requests == n + expected)
    assert(not io.open("/bridge/next.req"))
    f = assert(io.open("/bridge/result.json"))
    local result = f:read("a")
    f:close()
    assert(result:find(expected == 1 and "reply" or "refused"))
end
local before = #requests
assert(io.open("/bridge/next.req","w")):write(("f"):rep(64), "\t", ("2"):rep(32), "\t",clock,"\t",admin,"\t",recipient,"\tgive\tWood\t5"):close()
tick()
assert(#requests == before and not io.open("/bridge/next.req"))
send(admin, "give\tWood\t5", 1)
send(recipient, "give\tWood\t5", 0)
send(admin, "give\tWood\t0", 0)
send(admin, "give\tWood\t1\n", 0)
send(admin, "permission.grant", 0)
local status = assert(io.open("/bridge/status.json"))
assert(status:read("a"):find('"ownerId":"' .. admin .. '"'))
status:close()
print("Dashboard queue and owner validation passed")
for _, invalid in ipairs({"", "bad", ("0"):rep(32), admin .. "," .. recipient}) do
    local env = setmetatable({os={getenv=function(k)
        if k=="PALTOOLS_TRIAL" then return "true" end
        if k=="PALWORLD_PALLADIUM_ADMINS" then return invalid end
    end}}, {__index=_G})
    local policy = assert(loadfile(mods.."/PalTools/policy.lua","t",env))()
    assert(not pcall(policy,{}))
end
print("Blank, malformed, zero and multiple owner IDs refused")
