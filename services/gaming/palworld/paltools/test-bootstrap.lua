-- SPDX-License-Identifier: AGPL-3.0-only
-- Run once per clean image tree. Substitute only the engine and GH1 file APIs.
local mode, fault = assert(arg[1]), arg[2]
assert(mode == "baseline" or mode == "patched")
local mailbox = fault == "mailbox"
assert(os.getenv("PALTOOLS_BRIDGE") == (mailbox and "/bridge" or ""))
local scripts = assert(os.getenv("PALLADIUM_MODS_DIR")) .. "/Palladium/Scripts/"
package.path = scripts .. "?.lua;" .. package.path
local native = loadfile
-- GH1 ignores loadfile's mode and environment. Its dofile retains the
-- filename below LUA_MULTRET and counts it in the returned stack.
function loadfile(path)
    if fault == "adapter" and path:match("/owned.lua$") then
        return function() return function() error("adapter fault") end end
    end
    return native(path)
end
function dofile(path) return path, assert(native(path))() end

local hooks, timers, tick = {}, {}
function RegisterHook(path, callback) hooks[path] = callback end
function ExecuteInGameThread(fn) fn() end
function ExecuteWithDelay(_, fn) timers[#timers+1] = fn end
function LoopAsync(_, fn) tick = fn end
local function drain()
    for _ = 1, 50 do
        if #timers == 0 then return end
        local pending = timers
        timers = {}
        for _, fn in ipairs(pending) do fn() end
    end
    error("Timers did not settle")
end
local function mock(t)
    t = t or {}
    t.IsValid = function() return true end
    return t
end
local function text(s) return {ToString = function() return s end} end
local function ref(v) return {get = function() return v end} end
local function guid(n) return {A=n, B=n, C=n, D=n} end
local world, grants, spawns, xp, replies = mock(), {}, {}, {}, {}
local function player(word, name, x)
    local position = {X=x, Y=0, Z=0}
    local pawn = mock({
        K2_GetActorLocation = function() return position end,
        GetWorld = function() return world end,
    })
    local controller = mock({Pawn=pawn})
    local total = 0
    local inventory = mock({
        GetItemStackCount = function() return total end,
        AddItem_ServerInternal = function(_, item, count)
            total = total + count
            grants[#grants+1] = {item=item, count=count, target=word}
        end,
    })
    local state = mock({
        PlayerUId=guid(word), PlayerNamePrivate=text(name),
        GetPlayerController=function() return controller end,
        GetInventoryData=function() return inventory end,
        GetWorld=function() return world end,
    })
    controller.PlayerState, pawn.PlayerState = state, state
    return controller
end
local owner, guest = player(0xAAAAAAAA, "Owner", 0), player(0xBBBBBBBB, "Guest", 1000)
local manager = mock({
    NPCAIControllerBaseClass=mock(),
    SpawnNPCForServer=function(_, params)
        spawns[#spawns+1] = params
        local individual = mock({IndividualId={InstanceId=guid(1)},
            SaveParameter={CharacterID=text(params.CharacterID), Level=params.Level}})
        local actor = mock({CharacterParameterComponent=mock({IndividualParameter=individual}),
            K2_GetActorLocation=function() return params.Location end})
        return mock({TryGetIndividualParameter=function() return individual end,
                     TryGetIndividualActor=function() return actor end})
    end,
})
local util = mock({
    GetNPCManager=function() return manager end,
    GiveExpToAroundPlayerCharacter=function(_, w, pos, radius, amount)
        xp[#xp+1] = {world=w, pos=pos, radius=radius, amount=amount}
    end,
    SendSystemToPlayerChat=function(_, _, message, recipients)
        replies[#replies+1] = {message=message, target=recipients[1].A}
    end,
})
function FName(value) return value end
function StaticFindObject(path) if path:find("PalUtility", 1, true) then return util end end
function FindAllOf(name)
    if name == "PalPlayerState" then return {owner.PlayerState, guest.PlayerState} end
    return {}
end
function FindFirstOf(name) if name == "World" then return world end end

local clock = os.time()
os.time = function() return clock end
local logs = assert(os.getenv("PAL_ROOT")) .. "/logs/"
local function read(name)
    local f = assert(io.open(logs .. name))
    local value = f:read("a")
    f:close()
    return value
end
local function check_trace(stage, message)
    local actual = read("paltools-startup.log")
    assert(actual:find(stage .. ".failed", 1, true) and actual:find(message, 1, true)
        and actual:find("stack traceback:", 1, true), actual)
end
if mailbox then
    -- Redirect only the mailbox paths to the isolated test tree.
    local open, rename = io.open, os.rename
    local function fixture(path)
        if path == "/run/secrets/paltools" then return logs .. "key" end
        return (path:gsub("^/bridge/", logs))
    end
    io.open = function(path, mode) return open(fixture(path), mode) end
    os.rename = function(src, dst) return rename(fixture(src), fixture(dst)) end
    assert(io.open("/run/secrets/paltools", "w")):write(("f"):rep(64), "\n"):close()
end
local entry = assert(native(scripts .. "main.lua"))
if fault == "dependency" then
    package.preload["generated/capabilities"] = function() error("early dependency fault") end
    assert(not pcall(entry))
    assert(read("bridge-events.jsonl") == "")
    check_trace("bootstrap", "early dependency fault")
    print("Pre-bridge traceback passed")
    return
end
entry()
if fault == "policy" then
    check_trace("module.init", "PalTools requires exactly one nonzero PlayerUId")
    assert(not require("framework").mods.PalTools.ok)
    print("Module rejection traceback passed")
    return
end
if fault == "adapter" then check_trace("owned", "adapter fault") end
drain()
local hook = assert(hooks["/Script/Pal.PalPlayerController:EnterChat_Receive"])
local function chat(from, command)
    clock = clock + 3
    local n = #replies
    hook(ref(from), ref(text(command)))
    assert(#replies == n, "unexpected immediate dispatch")
    tick()
    drain()
    assert(#replies > n, "missing response to " .. command)
    for i = n+1, #replies do
        assert(replies[i].target == from.PlayerState.PlayerUId.A)
    end
    return replies[n+1].message
end
local commands = {"!give @me Wood 1000", "!pal.spawn @me SheepBall 50", "!xp @me 1000"}
local help = chat(owner, "!help")
assert(help:find(mode == "baseline" and "!give" or "!help", 1, true), help)
for _, command in ipairs(commands) do
    local denial = chat(guest, command)
    assert(denial:find("denied") or denial:find("not allowed") or denial:find("may not use"), denial)
    assert(#grants + #spawns + #xp == 0)
end
local given = chat(owner, commands[1])
assert(#grants == 1 and grants[1].item == "Wood" and grants[1].count == 1000
       and grants[1].target == 0xAAAAAAAA, given)
local spawned = chat(owner, commands[2])
assert(#spawns == 1 and spawns[1].CharacterID == "SheepBall" and spawns[1].Level == 50
       and spawns[1].Location.X == 300, spawned)
local awarded = chat(owner, commands[3])
assert(awarded:find("XP requested", 1, true), awarded)
assert(given:find(mode == "baseline" and "1000" or "increase confirmed", 1, true), given)
assert(spawned:find("spawn", 1, true), spawned)
assert(#xp == 1 and xp[1].world == world and xp[1].pos.X == 0 and xp[1].amount == 1000
       and xp[1].radius == 100, awarded)
local events = assert(io.open(os.getenv("PAL_ROOT") .. "/logs/bridge-events.jsonl"))
local log = events:read("a")
events:close()
for _, marker in ipairs({"bridge.ready", "bridge.hook", "player.chat", "!help", table.unpack(commands)}) do
    assert(log:find(marker, 1, true), marker)
end
if mode == "patched" then
    local startup = read("paltools-startup.log")
    for _, stage in ipairs({"shell.prepared", "lua.entry", "dependencies.ready", "capabilities.ready",
        "bridge.initializing", "commands.ready", mailbox and "mailbox.ready" or "mailbox.disabled", "palladium.returned", "chat.registered",
        "dispatch.tick", "chat.received", "command.dispatch"}) do
        assert(startup:find(stage, 1, true), stage)
    end
    assert(not startup:find("!give", 1, true) and not startup:find(("A"):rep(32), 1, true))
    if mailbox then
        assert(startup:find("mailbox.polled", 1, true))
        assert(read("status.json"):find('"online":true', 1, true))
        assert(not startup:find(("f"):rep(64), 1, true))
    end
    if not fault then
        assert(startup:find("owned.ready", 1, true) and not startup:find(".failed", 1, true), startup)
    end
end
print(mode .. " full chat bootstrap passed" .. (fault and " with " .. fault or ""))
