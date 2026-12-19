-- SPDX-License-Identifier: AGPL-3.0-only
-- Run once per clean image tree. Substitute only the engine and GH1 file APIs.
local mode = assert(arg[1])
assert(mode == "baseline" or mode == "give")
local scripts = assert(os.getenv("PALLADIUM_MODS_DIR")) .. "/Palladium/Scripts/"
package.path = scripts .. "?.lua;" .. package.path
local native = loadfile
-- GH1 ignores loadfile's mode and environment. Its dofile retains the
-- filename below LUA_MULTRET and counts it in the returned stack.
function loadfile(path) return native(path) end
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
assert(native(scripts .. "main.lua"))()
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
assert(help:find("!give", 1, true), help)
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
assert(given:find("1000", 1, true), given)
assert(spawned:find("spawn", 1, true), spawned)
assert(#xp == 1 and xp[1].world == world and xp[1].pos.X == 0 and xp[1].amount == 1000
       and xp[1].radius == 100, awarded)
local events = assert(io.open(os.getenv("PAL_ROOT") .. "/logs/bridge-events.jsonl"))
local log = events:read("a")
events:close()
for _, marker in ipairs({"bridge.ready", "bridge.hook", "player.chat", "!help", table.unpack(commands)}) do
    assert(log:find(marker, 1, true), marker)
end
assert((help:find("!pal.give", 1, true) ~= nil) == (mode == "give"))
print(mode .. " full chat bootstrap passed")
if mode == "baseline" then return end

-- Only engine objects are simulated. Use the actual permission resolver,
-- EnterChat callback, player-name cache, timer, dispatch and message path.
local function storage(n)
    local slots = {}
    for i=1, n do
        slots[i] = mock({
            IsEmpty = function(self) return self.handle == nil end,
            IsLocked = function(self) return self.locked == true end,
            GetHandle = function(self) return self.handle end,
        })
    end
    return mock({
        ID = {ID=guid(n)}, SlotArray = {GetArrayNum=function() return n end},
        Get = function(_, i) return slots[i+1] end,
        FindEmptySlot = function()
            for _, slot in ipairs(slots) do if slot:IsEmpty() then return slot end end
        end,
    })
end
local behavior, calls, recipient = "box", 0
local function setup(player)
    local state = player.PlayerState
    local party, box = storage(2), storage(5)
    local store = mock({TargetContainer=box, OwnerPlayerUId=state.PlayerUId})
    state.GetPalStorage = function() return store end
    state.GetPalPlayerOtomoData = function() return mock({OtomoCharacterContainerId=party.ID}) end
    state.RequestSpawnMonsterForPlayer = function(self, id, quantity, level)
        calls, recipient = calls+1, self
        assert(quantity == 1)
        if behavior == "noop" then return end
        local instance = {InstanceId=guid(calls)}
        local save = {OwnerPlayerUId=behavior == "wrong" and guid(42) or self.PlayerUId,
            CharacterID=text(id), Level=level, IsPlayer=false}
        local parameter = mock({IndividualId=instance, SaveParameter=save})
        local slot = (behavior == "party" and party or box):FindEmptySlot()
        slot.handle = mock({ID=instance, TryGetIndividualParameter=function() return parameter end})
    end
    state.party = party
    return box
end
local box = setup(owner)
setup(guest)
util.GetCharacterContainerManager = function(_, state)
    return mock({GetContainer=function(_, id) assert(id == state.party.ID); return state.party end})
end
local function trace(file)
    local f = assert(io.open(os.getenv("PAL_ROOT") .. "/logs/" .. file .. ".log"))
    local data = f:read("a")
    f:close()
    return data
end
local stage = os.getenv("PALGIFT_TRACE") or "off"
if os.getenv("PALGIFT_TRACE") then
    assert(trace("xp"):match("command.authorized.*game.enter.*before GiveExpToAroundPlayerCharacter.*after GiveExpToAroundPlayerCharacter.*after reply"))
end
local command = "!pal.give @me SheepBall 50"
assert(chat(guest, command):find("not allowed"))
assert(not trace("palgift"):find("command.enter", 1, true))
if stage ~= "request" then
    local response = chat(owner, command)
    local markers = trace("palgift")
    local boundary = {
        player = {"after recipient", "before inventory"},
        capacity = {"after capacity", "before StaticFindObject"},
        inventory = {"after inventory", "before read.RequestSpawnMonsterForPlayer"},
        fname = {"after FName", "before call.RequestSpawnMonsterForPlayer"},
    }
    local limit = boundary[stage] or {"command.disabled", "before queue"}
    assert(response:find(boundary[stage] and "Diagnostic stop" or "disabled"), response)
    assert(calls == 0 and markers:find(limit[1], 1, true) and not markers:find(limit[2], 1, true))
    print("PalGift stop passed", stage)
    return
end
for _, args in ipairs({"@Missing SheepBall 50", "@me SheepBall 0", "@me SheepBall 101",
    "@me SheepBall 1.2", "@me SheepBall 5 1", "@me FakeID 50", "@me BOSS_SheepBall 50"}) do
    chat(owner, "!pal.give " .. args)
end
assert(calls == 0)
box:Get(0).locked = true
assert(chat(owner, command):find("unlocked") and calls == 0)
box:Get(0).locked = false
assert(chat(owner, command):find("Owned Pal verified") and calls == 1 and recipient == owner.PlayerState)
local markers = trace("palgift")
assert(markers:match("before call.GetPalStorage.*after call.GetPalStorage.*after capacity.*after call.GetContainer"))
assert(markers:match("before FName.*after FName.*before call.RequestSpawnMonsterForPlayer.*after call.RequestSpawnMonsterForPlayer.*before ownership.*after ownership.*ownership.match"))
behavior = "party"
assert(chat(owner, "!pal.give @Guest SheepBall 50"):find("Owned Pal verified"))
assert(calls == 2 and recipient == guest.PlayerState)
assert(chat(owner, "!pal.give target=" .. ("B"):rep(32) .. " SheepBall 50"):find("Owned Pal verified"))
assert(calls == 3 and recipient == guest.PlayerState)
owner.PlayerState.PlayerNamePrivate = text("Guest")
assert(chat(owner, "!pal.give @Guest SheepBall 50"):find("unique online") and calls == 3)
owner.PlayerState.PlayerNamePrivate = text("Owner")
behavior = "noop"
assert(chat(owner, "!pal.give SheepBall 50"):find("unconfirmed") and calls == 4)
behavior = "wrong"
assert(chat(owner, command):find("unconfirmed") and calls == 5)
box.FindEmptySlot = function() return nil end
assert(chat(owner, command):find("unlocked") and calls == 5)
assert(#spawns == 1, "Unexpected wild spawn")
print("PalGift ownership, capacity, target, denial and no-retry checks passed")
