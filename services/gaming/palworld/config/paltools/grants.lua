-- SPDX-License-Identifier: AGPL-3.0-only
local function number(raw, max)
    local n = raw and raw:match("^[1-9]%d*$") and tonumber(raw)
    if n and n <= max then return n end
end

return function(register, catalog, load_module)
    local xp = load_module("xp").commands["!xp"].run
    register("count", "!count @player item", true, function(ctx, args)
        local id = args[1]
        if #args ~= 1 or not catalog.item[id] then return ctx.reject("Example: !count Wood") end
        ctx.call("player.count_item", {item = id}, function(ok, _, data)
            local count = ok and tonumber(data.count)
            ctx.reply(count and (id .. " x " .. count) or "Inventory count unavailable.")
        end)
    end)
    register("give", "!give @player item count", true, function(ctx, args)
        local id, count = args[1], number(args[2], ctx.limit.item)
        if #args ~= 2 or not count or not catalog.item[id] then
            return ctx.reject("Example: !g Wood 1000 (1-9999).")
        end
        ctx.call("player.give_item", {item = id, count = count}, function(ok, _, data)
            ctx.reply(ok and tonumber(data.gained) == count and "Inventory increase confirmed."
                or "Quantity unconfirmed. Check inventory before retrying.")
        end)
    end)
    register("pal.spawn", "!pal.spawn @player species level", true, function(ctx, args)
        local level = number(args[2], ctx.limit.level)
        if #args ~= 2 or not catalog.pal[args[1]] or not level then
            return ctx.reject("Example: !ps SheepBall 50 (1-100).")
        end
        ctx.call("pal.spawn", {species = args[1], level = level}, function(ok)
            ctx.reply(ok and "Wild spawn requested. Check nearby." or "Spawn unconfirmed. Check before retrying.")
        end)
    end)
    register("xp", "!xp @player amount", true, function(ctx, args)
        if #args ~= 1 or not number(args[1], ctx.limit.xp) then return ctx.reject("Example: !xp 1000 (positive signed integer).") end
        -- PalUtility takes float XP. Reject non-representable integers.
        local n = tonumber(args[1])
        if string.unpack("f", string.pack("f", n)) ~= n then
            return ctx.reject("That amount loses precision. Split the XP into smaller grants.")
        end
        xp({subject = {id = ctx.caller}}, "@me " .. args[1], {message = function(_, msg) ctx.reply(msg) end},
            {amount = args[1]}, ctx.target)
    end)
end
