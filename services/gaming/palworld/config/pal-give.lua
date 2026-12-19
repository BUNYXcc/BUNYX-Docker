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

local function guid(g)
    local id = ("%08X%08X%08X%08X"):format(g.A % 0x100000000, g.B % 0x100000000,
        g.C % 0x100000000, g.D % 0x100000000)
    assert(id ~= ("0"):rep(32))
    return id
end

local function valid(obj)
    return obj and obj:IsValid()
end

-- Recheck the framework's resolution against current server state. Never
-- substitute the sender if a name becomes ambiguous or the target leaves.
local function recipient(target, name)
    local found, matches = nil, 0
    for _, state in ipairs(FindAllOf("PalPlayerState")) do
        if valid(state) then
            local named = not name or state.PlayerNamePrivate:ToString():lower() == name
            if name and named then matches = matches + 1 end
            if guid(state.PlayerUId) == target then
                if found or not named then return end
                found = state
            end
        end
    end
    if not found or (name and matches ~= 1) then return end
    local controller = found:GetPlayerController()
    if valid(controller) and valid(controller.Pawn) then return found end
end

-- Only plain GUIDs leave this game-thread callback. A full or unreadable
-- personal box blocks the request even if the party has room.
local function inventory(state, target, before)
    local storage = state:GetPalStorage()
    assert(valid(storage) and guid(storage.OwnerPlayerUId) == target)
    local box = storage.TargetContainer
    assert(valid(box))
    if not before then
        local slot = box:FindEmptySlot()
        if not valid(slot) or slot:IsEmpty() ~= true or slot:IsLocked() ~= false then return end
    end
    local utility = StaticFindObject("/Script/Pal.Default__PalUtility")
    assert(valid(utility))
    local manager = utility:GetCharacterContainerManager(state)
    local data = state:GetPalPlayerOtomoData()
    assert(valid(manager) and valid(data))
    local party = manager:GetContainer(data.OtomoCharacterContainerId)
    assert(valid(party) and guid(party.ID.ID) == guid(data.OtomoCharacterContainerId.ID))
    local ids, added = {}, nil
    for _, container in ipairs({party, box}) do
        local size = container.SlotArray:GetArrayNum()
        assert(size > 0 and size <= 4096)
        for i = 0, size - 1 do
            local slot = container:Get(i)
            assert(valid(slot))
            local empty = slot:IsEmpty()
            assert(type(empty) == "boolean")
            if not empty then
                local handle = slot:GetHandle()
                assert(valid(handle))
                local id = guid(handle.ID.InstanceId)
                assert(not ids[id])
                ids[id] = true
                if before and not before[id] then
                    assert(not added)
                    local parameter = handle:TryGetIndividualParameter()
                    assert(valid(parameter) and guid(parameter.IndividualId.InstanceId) == id)
                    local save = parameter.SaveParameter
                    assert(save.IsPlayer == false and guid(save.OwnerPlayerUId) == target)
                    added = {species = save.CharacterID:ToString(), level = save.Level}
                end
            end
        end
    end
    if before then
        for id in pairs(before) do assert(ids[id]) end
    end
    return ids, added
end

local function log(message)
    local file = io.open(os.getenv("PAL_ROOT") .. "/logs/palgift.log", "a")
    if file then
        file:write(os.time(), " ", message, "\n")
        file:close()
    end
end

local function run(event, rest, pal, params, target)
    local caller = event.subject.id
    local function reply(text) pal.player.message(caller, {text = text}) end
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
    if pending[target] then return reply("A Pal grant is pending for that player.") end
    if type(ExecuteInGameThread) ~= "function" or type(ExecuteWithDelay) ~= "function" then
        return reply("Pal grant scheduler unavailable.")
    end
    local failure = "Pal grant unconfirmed. Inspect party and Palbox before retrying."
    local function finish(text)
        pending[target] = nil
        reply(text)
    end
    local function schedule(fn)
        local queued = pcall(ExecuteInGameThread, function()
            local ok, result = xpcall(fn, debug.traceback)
            if not ok then
                log(tostring(result))
                finish(failure)
            elseif result then finish(result) end
        end)
        if not queued then finish(failure) end
    end
    pending[target] = true
    schedule(function()
        local state = recipient(target, name)
        if not state then return "Need a unique online player with an active character." end
        local before = inventory(state, target)
        if not before then return "Need an empty unlocked personal Palbox slot." end
        -- Void server RPC. Never retry it or fall back to a wild spawn.
        state:RequestSpawnMonsterForPlayer(FName(id), 1, level)
        ExecuteWithDelay(1500, function()
            schedule(function()
                local current = recipient(target, name)
                if not current then return failure end
                local _, added = inventory(current, target, before)
                if added and added.species == id and added.level == level then
                    return "Owned Pal verified: " .. id .. " level " .. level
                end
                return failure
            end)
        end)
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
