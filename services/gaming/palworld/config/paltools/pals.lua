-- SPDX-License-Identifier: AGPL-3.0-only
-- BUNYX PalTools trial. Only IDs and plain values cross the scheduler.
local pending = {}
local function run(ctx, key, prefix, value, extra)
    local target = ctx.target
    local giving = key == "give"
    if type(ExecuteInGameThread) ~= "function" or (giving and type(ExecuteWithDelay) ~= "function") then
        return ctx.reject("Pal scheduler unavailable.")
    end
    if pending[target] then return ctx.reject("A Pal request is in progress.") end
    local installed, owned = pcall(require, "paltools.owned")
    if not installed then return ctx.reject("Pal trial adapter unavailable.") end
    pending[target] = true
    local function finish(message)
        pending[target] = nil
        ctx.reply(message or "Unverified. Check trial for changes or a wild spawn before retrying.")
    end
    local function dispatch(id)
        local queued = pcall(ExecuteInGameThread, function()
            local ok, message, fresh = pcall(owned, target, key, id, value, extra)
            if ok and giving and not id and fresh then
                if pcall(ExecuteWithDelay, 1500, function() dispatch(fresh) end) then return end
            end
            finish(ok and message or nil)
        end)
        if not queued then finish() end
    end
    dispatch(prefix)
end

local function integer(token, min, max)
    local n = token and token:match("^%d%d?%d?$") and tonumber(token)
    if n and n >= min and n <= max then return n end
end

local fields = {level="level", hp="talentHp", melee="talentMelee", shot="talentShot",
    defense="talentDefense", soulattack="rankAttack", souldefense="rankDefence"}
local work = {fire=1, water=2, plant=3, power=4, craft=5, gather=6, wood=7, mine=8,
    oil=9, medicine=10, cool=11, transport=12, ranch=13}
-- The pinned catalog groups several scripted NPCs with "normal" Pals.
-- Exclude role-specific actors while accepting ordinary elemental variants.
local special = {boss=true, gym=true, raid=true, predator=true, summon=true, police=true, quest=true}
local function ordinary(id)
    id = id:lower()
    return not (special[id:match("^([a-z]+)_")] or id:match("^yakushimaboss")
        or id:find("_quest_", 1, true) or id:match("_oilrig$") or id:match("_tower$"))
end

return function(register, catalog)
    register("pal.list", "!pal.list @player [page]", true, function(ctx, args)
        local page = integer(args[1] or "1", 1, 999)
        if not page or #args > 1 then return ctx.reject("Use page 1-999.") end
        run(ctx, "list", nil, page)
    end)

    register("pal.give", "!pal.give @player species level", true, function(ctx, args)
        local level = integer(args[2], 1, ctx.limit.level)
        if #args ~= 2 or not level then
            return ctx.reject("Usage: !pg SheepBall 50 (level 1-" .. ctx.limit.level .. ")")
        end
        if not catalog.pal[args[1]] or not ordinary(args[1]) then
            return ctx.reject("Use an ordinary Pal species. Try !sp lamball.")
        end
        run(ctx, "give", nil, args[1], level)
    end)

    local function command(name, usage, parse)
        local help = "!pal." .. name .. " @player id" .. usage
        register("pal." .. name, help, true, function(ctx, args)
            local id = args[1] or ""
            local key, value, extra = parse(ctx, args)
            if not key or (#id ~= 12 and #id ~= 32) or not id:match("^%x+$") or id:match("^0+$") then
                return ctx.reject(help)
            end
            run(ctx, key, id:upper(), value, extra)
        end)
    end

    command("inspect", " [1-4]", function(_, a)
        local page = integer(a[2] or "1", 1, 4)
        if #a <= 2 and page then return "inspect", page end
    end)
    command("heal", "", function(_, a) if #a == 1 then return "heal" end end)
    command("edit", " level|hp|melee|shot|defense|soulattack|souldefense n", function(ctx, a)
        local key = fields[a[2]]
        local level = key == "level"
        local soul = key == "rankAttack" or key == "rankDefence"
        local n = integer(a[3], level and 1 or 0, level and ctx.limit.level or soul and 10 or 100)
        if #a == 3 and n then return key, n end
    end)
    command("condense", " stars", function(_, a)
        local stars = integer(a[2], 0, 4)
        if #a == 2 and stars then return "rank", stars + 1 end
    end)
    command("work", " speed 0-10|skill name", function(_, a)
        if #a ~= 3 then return end
        local n = integer(a[3], 0, 10)
        if a[2] == "speed" and n then return "rankCraftSpeed", n end
        if a[2] == "skill" and work[a[3]] then return "suitability", work[a[3]] end
    end)
    command("passive", " add|remove skill", function(_, a)
        local skill = a[3]
        if #a == 3 and (a[2] == "add" or a[2] == "remove") and skill ~= "Rare"
            and catalog.passive[skill] and catalog.item["PalPassiveSkillChange_" .. skill] then
            return "passive", a[2], skill
        end
    end)
    command("sanity", "", function(_, a) if #a == 1 then return "sanity" end end)
    command("feed", "", function(_, a) if #a == 1 then return "hunger" end end)
end
