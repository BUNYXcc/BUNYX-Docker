-- SPDX-License-Identifier: AGPL-3.0-only
-- BUNYX PalTools. All targets and command permissions come from the dispatcher.
local function manual(id)
    return function(ctx, args)
        local count = #args == 1 and args[1]:match("^[1-9]%d*$") and tonumber(args[1])
        if not count or count > ctx.limit.manual then
            return ctx.reject("Specify a positive manual count from 1 to 9999.")
        end
        ctx.call("player.give_item", { item = id, count = count }, function(ok, _, data)
            if not ok or not data or tonumber(data.gained) ~= count then
                return ctx.reply("Manual quantity unconfirmed. Check inventory before retrying.")
            end
            ctx.reply("Manuals received. Use each manual in inventory for one point.")
        end)
    end
end

local function heal(ctx, args)
    if #args ~= 0 then return ctx.reject("Usage: !heal @player") end
    ctx.call("player.heal", {}, function(ok)
        ctx.reply(ok and "Heal requested. Check health, hunger and shield." or "Heal failed. Check character.")
    end)
end

local function teleport(ctx, args)
    if #args ~= 0 or ctx.target == ctx.caller then
        return ctx.reject("Use !tp @Name to bring another online player to you.")
    end
    ctx.call("player.teleport", { to = ctx.caller }, function(ok)
        ctx.reply(ok and "Teleport requested. Check arrival." or "Teleport failed. Check both players.")
    end)
end

-- Palladium stores held effects across restarts. Calling off without a matching
-- on may zero DefenseUp. Keep our own per-recipient marker across sessions.
local marker = "immortal"
local pending = {}
local function god(ctx, args)
    if #args ~= 1 or (args[1] ~= "on" and args[1] ~= "off") then
        return ctx.reject("Usage: !god @player on|off")
    end
    local id, pal, enable = ctx.target, ctx.pal, args[1] == "on"
    if pending[id] or (pal.tag(id, marker) == "on") == enable then
        return ctx.reject("Already requested or no matching PalTools hold.")
    end
    pending[id] = true
    ctx.call("player.set_immortal", { on = enable }, function(ok, _, data)
        if not ok or not data or data.immortal ~= tostring(enable) then
            -- Keep the lock on uncertainty. Writes can precede a native rejection.
            return ctx.reply("God mode unconfirmed. Stop trial and restore snapshot.")
        end
        local saved
        if enable then
            saved = pal.set_tag(id, marker, "on")
        else
            saved = pal.delete_tag(id, marker)
        end
        if not saved then return ctx.reply("Hold tracking failed. Stop trial and restore snapshot.") end
        pending[id] = nil
        ctx.reply(enable and "God mode on. Lethal hits can still kill." or "God mode off. Verify defense.")
    end)
end

-- Clock operation used by dkoz/AdminCommands handleSetTime.
local function time(ctx, args)
    local hour = #args == 1 and args[1]:match("^%d%d?$") and tonumber(args[1])
    if not hour or hour > 23 then return ctx.reject("Usage: !time 0-23") end
    if type(ExecuteInGameThread) ~= "function" then return ctx.reject("Game thread unavailable.") end
    ExecuteInGameThread(function()
        local ok, requested = pcall(function()
            local clock = FindFirstOf("PalTimeManager")
            if not clock or not clock:IsValid() then return false end
            return clock:SetGameTime_FixDay(hour) ~= false
        end)
        ctx.reply(ok and requested and "Time change requested. Check the world clock."
            or "Clock unavailable or call failed. Verify world time.")
    end)
end

return function(register)
    register("tech.points", "!tech.points @player count (manuals)", true, manual("TechnologyBook_G1"))
    register("tech.ancient", "!tech.ancient @player count (manuals)", true, manual("AncientTechnologyBook_G1"))
    register("heal", "!heal @player", true, heal)
    register("god", "!god @player on|off", true, god)
    register("tp", "!tp @Name (bring here)", true, teleport)
    register("time", "!time 0-23", false, time)
end
