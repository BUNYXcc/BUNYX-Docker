-- Palladium 4.27.6 has no XP capability. Use the PalUtility call documented
-- by dkoz/AdminCommands (Scripts/modules/items.lua), without its extra hooks.
-- Only the isolated PalGift launcher sets this. No chat text or player IDs.
local function trace(label)
    if not os.getenv("PALGIFT_TRACE") then return end
    local file = io.open(os.getenv("PAL_ROOT") .. "/logs/xp.log", "a")
    if file then
        file:write(os.time(), " ", label, "\n")
        file:flush()
        file:close()
    end
end

local function player_id(state)
    -- Match Palladium's uppercase PlayerUId, including signed GUID words.
    local uid = state.PlayerUId
    return string.format("%08X%08X%08X%08X", uid.A % 0x100000000, uid.B % 0x100000000,
        uid.C % 0x100000000, uid.D % 0x100000000)
end

local function award(target, amount)
    local player, others = nil, {}
    for _, state in ipairs(FindAllOf("PalPlayerState")) do
        if state:IsValid() then
            local controller = state:GetPlayerController()
            local pawn = controller and controller:IsValid() and controller.Pawn
            if pawn and pawn:IsValid() then
                if player_id(state) == target then
                    if player then return "Duplicate player ID. XP cancelled." end
                    player = pawn
                else
                    others[#others + 1] = pawn
                end
            end
        end
    end
    if not player then return "No active character for that player." end

    -- The engine awards by radius. Keep a two-metre buffer around the
    -- one-metre request and never substitute the caller for a missing target.
    local at = player:K2_GetActorLocation()
    for _, other in ipairs(others) do
        local pos = other:K2_GetActorLocation()
        local dx, dy, dz = pos.X - at.X, pos.Y - at.Y, pos.Z - at.Z
        if dx*dx + dy*dy + dz*dz <= 200*200 then
            return "XP cancelled. Move the recipient away from other players."
        end
    end
    local utility = StaticFindObject("/Script/Pal.Default__PalUtility")
    local world = player:GetWorld()
    if not (utility and utility:IsValid() and world and world:IsValid()) then
        return "XP unavailable on this server."
    end
    trace("before GiveExpToAroundPlayerCharacter")
    utility:GiveExpToAroundPlayerCharacter(world, at, 100.0, amount, true)
    trace("after GiveExpToAroundPlayerCharacter")
    return "XP requested. Check the recipient and party before retrying."
end

return {
    name = "Bunyx",
    version = "1.0.0",
    api = 1,
    permissions = {
        { node = "bunyx.xp", description = "Request XP near a player", default = "deny" },
    },
    commands = {
        ["!xp"] = {
            node = "bunyx.xp",
            target = "player",
            params = { { name = "amount", kind = "int" } },
            help = "!xp @me 100 or !xp @Name 100. Keep other players away.",
            run = function(event, args, pal, params, target)
                trace("command.authorized")
                local caller = event.subject.id
                local raw = args:match("^@%S+%s+([1-9]%d*)%s*$")
                local amount = tonumber(raw)
                if not amount or amount > 100000 or raw ~= params.amount then
                    return pal.message(caller, "Usage: !xp @Name <1-100000>")
                end
                if not target or #target ~= 32 or not target:match("^%x+$")
                    or target == string.rep("0", 32) or type(ExecuteInGameThread) ~= "function" then
                    return pal.message(caller, "XP unavailable. Check target ID and game thread.")
                end
                -- The framework checks the node before dispatching this handler.
                -- Resolve all engine objects on the game thread, never the chat worker.
                ExecuteInGameThread(function()
                    trace("game.enter")
                    local ok, result = pcall(award, target, amount)
                    trace(ok and "before reply" or "award.error")
                    pal.message(caller, ok and result or "XP call failed. Verify XP before retrying.")
                    trace("after reply")
                end)
            end,
        },
    },
}
