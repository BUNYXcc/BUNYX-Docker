-- SPDX-License-Identifier: AGPL-3.0-only
-- A single module for the stock Palladium 4.27.6 dispatcher.
local species = require("generated/capabilities").species
local pending = {}
local special = {boss=true, gym=true, raid=true, predator=true, summon=true, police=true, quest=true}
local usage = "!pal.give @me SheepBall 50 or !pal.give @Name Species Level"

local function ordinary(id)
    local key = id:lower()
    return species[key] == id and not (special[key:match("^([a-z]+)_")] or key:match("^yakushimaboss")
        or key:find("_quest_", 1, true) or key:match("_oilrig$") or key:match("_tower$"))
end

-- Diagnostics only. Flush before touching native memory. Never stringify userdata.
local stage = os.getenv("PALGIFT_TRACE") or "off"
local trace = assert(io.open(os.getenv("PAL_ROOT") .. "/logs/palgift.log", "a"))
local function log(message)
    assert(trace:write(os.time(), " ", message, "\n"))
    assert(trace:flush())
end

local function step(label, fn, ...)
    log("before " .. label)
    local result = fn(...)
    log("after " .. label)
    return result
end

local function read(obj, key)
    log("before read." .. key)
    local value = obj[key]
    log("after read." .. key)
    return value
end

-- Split __index from __call. The latter includes marshalling and ProcessEvent.
local function call(obj, key, ...)
    local fn = read(obj, key)
    return step("call." .. key, fn, obj, ...)
end

local function guid(g)
    local function word(k) return read(g, k) % 0x100000000 end
    local id = ("%08X%08X%08X%08X"):format(word("A"), word("B"), word("C"), word("D"))
    assert(id ~= ("0"):rep(32))
    return id
end

local function valid(obj)
    return obj and call(obj, "IsValid")
end

-- Recheck the framework's resolution against current server state. Never
-- substitute the sender if a name becomes ambiguous or the target leaves.
local function recipient(target, name)
    local found, matches = nil, 0
    for _, state in ipairs(step("FindAllOf", FindAllOf, "PalPlayerState")) do
        if valid(state) then
            local named = not name or call(read(state, "PlayerNamePrivate"), "ToString"):lower() == name
            if name and named then matches = matches + 1 end
            if guid(read(state, "PlayerUId")) == target then
                if found or not named then return end
                found = state
            end
        end
    end
    if not found or (name and matches ~= 1) then return end
    local controller = call(found, "GetPlayerController")
    if valid(controller) and valid(read(controller, "Pawn")) then return found end
end

-- Only plain GUIDs leave this game-thread callback. A full or unreadable
-- personal box blocks the request even if the party has room.
local function inventory(state, target, before)
    local storage = call(state, "GetPalStorage")
    assert(valid(storage) and guid(read(storage, "OwnerPlayerUId")) == target)
    local box = read(storage, "TargetContainer")
    assert(valid(box))
    if not before then
        log("before capacity")
        local slot = call(box, "FindEmptySlot")
        if not valid(slot) or call(slot, "IsEmpty") ~= true or call(slot, "IsLocked") ~= false then
            log("after capacity.blocked")
            return
        end
        log("after capacity")
        if stage == "capacity" then return {} end
    end
    local utility = step("StaticFindObject", StaticFindObject, "/Script/Pal.Default__PalUtility")
    assert(valid(utility))
    local manager = call(utility, "GetCharacterContainerManager", state)
    local data = call(state, "GetPalPlayerOtomoData")
    assert(valid(manager) and valid(data))
    local party = call(manager, "GetContainer", read(data, "OtomoCharacterContainerId"))
    assert(valid(party) and guid(read(read(party, "ID"), "ID")) == guid(read(read(data, "OtomoCharacterContainerId"), "ID")))
    local ids, added = {}, nil
    for position, container in ipairs({party, box}) do
        local kind = position == 1 and "party" or "box"
        local size = call(read(container, "SlotArray"), "GetArrayNum")
        assert(size > 0 and size <= 4096)
        for i = 0, size - 1 do
            log(kind .. ".slot " .. i)
            local slot = call(container, "Get", i)
            assert(valid(slot))
            local empty = call(slot, "IsEmpty")
            assert(type(empty) == "boolean")
            if not empty then
                local handle = call(slot, "GetHandle")
                assert(valid(handle))
                local id = guid(read(read(handle, "ID"), "InstanceId"))
                assert(not ids[id])
                ids[id] = true
                if before and not before[id] then
                    assert(not added)
                    local parameter = call(handle, "TryGetIndividualParameter")
                    assert(valid(parameter) and guid(read(read(parameter, "IndividualId"), "InstanceId")) == id)
                    local save = read(parameter, "SaveParameter")
                    assert(read(save, "IsPlayer") == false and guid(read(save, "OwnerPlayerUId")) == target)
                    added = {species = call(read(save, "CharacterID"), "ToString"), level = read(save, "Level")}
                end
            end
        end
    end
    if before then
        for id in pairs(before) do assert(ids[id]) end
    end
    return ids, added
end

local function run(event, rest, pal, params, target)
    log("command.enter")
    local caller = event.subject.id
    local function reply(text) step("reply", pal.player.message, caller, {text = text}) end
    local token, id, level = rest:match("^(%S+)%s+([%w_]+)%s+([1-9]%d*)%s*$")
    if not token then id, level = rest:match("^([%w_]+)%s+([1-9]%d*)%s*$") end
    if not id or params.species ~= id or params.level ~= level or tonumber(level) > 100
        or not ordinary(id) or not target or #target ~= 32 or not target:match("^%x+$") then
        return reply(usage)
    end
    local name
    if not token or token == "@me" then
        if target ~= caller then return reply(usage) end
    elseif token:match("^@.+") then
        name = token:sub(2):lower()
    elseif token ~= "target=" .. target then
        return reply(usage)
    end
    target, level = target:upper(), tonumber(level)
    if stage ~= "player" and stage ~= "capacity" and stage ~= "inventory"
        and stage ~= "fname" and stage ~= "request" then
        log("command.disabled")
        return reply("Pal grant disabled after native crash.")
    end
    if pending[target] then return reply("A Pal grant is pending for that player.") end
    if type(ExecuteInGameThread) ~= "function" or type(ExecuteWithDelay) ~= "function" then
        return reply("Pal grant scheduler unavailable.")
    end
    local failure = "Pal grant unconfirmed. Inspect party and Palbox before retrying."
    local function finish(text)
        pending[target] = nil
        reply(text)
    end
    local function schedule(phase, fn)
        log("before queue." .. phase)
        local queued = pcall(ExecuteInGameThread, function()
            log("enter game." .. phase)
            local ok, result = xpcall(fn, debug.traceback)
            if not ok then
                log("lua.error " .. phase)
                finish(failure)
            elseif result then finish(result) end
            log("exit game." .. phase)
        end)
        log(queued and "after queue." .. phase or "queue.error " .. phase)
        if not queued then finish(failure) end
    end
    pending[target] = true
    schedule("preflight", function()
        local state = step("recipient", recipient, target, name)
        if not state then return "Need a unique online player with an active character." end
        local stop = "Diagnostic stop. No grant requested."
        if stage == "player" then return stop end
        log("before inventory")
        local before = inventory(state, target)
        log("after inventory")
        if not before then return "Need an empty unlocked personal Palbox slot." end
        if stage == "capacity" or stage == "inventory" then return stop end
        assert(valid(state))
        local request = read(state, "RequestSpawnMonsterForPlayer")
        local species_name = step("FName", FName, id)
        if stage ~= "request" then return stop end
        step("call.RequestSpawnMonsterForPlayer", request, state, species_name, 1, level)
        log("before delay")
        ExecuteWithDelay(1500, function()
            log("delay.enter")
            schedule("verify", function()
                local current = step("verify.recipient", recipient, target, name)
                if not current then return failure end
                log("before ownership")
                local _, added = inventory(current, target, before)
                log("after ownership")
                if added and added.species == id and added.level == level then
                    log("ownership.match")
                    return "Owned Pal verified: " .. id .. " level " .. level
                end
                return failure
            end)
        end)
        log("after delay")
    end)
end

log("module.loaded")
return {
    name = "PalGift", version = "1.0.0", api = 1,
    permissions = {{node = "palgift.give", default = "deny", description = "Grant one owned Pal"}},
    commands = {["!pal.give"] = {
        node = "palgift.give", help = usage, target = "player", run = run,
        params = {{name = "species", kind = "item_id"}, {name = "level", kind = "int"}},
    }},
}
