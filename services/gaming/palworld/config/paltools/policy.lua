-- SPDX-License-Identifier: AGPL-3.0-only
local function valid(id)
    return type(id) == "string" and #id == 32 and id:match("^%x+$") and id ~= string.rep("0",32)
end

return function(commands)
    assert(os.getenv("PALTOOLS_TRIAL") == "true", "Trial required")
    local owner = (os.getenv("PALWORLD_PALLADIUM_ADMINS") or ""):upper()
    assert(valid(owner), "PalTools requires exactly one nonzero PlayerUId")
    local disabled = {}
    for name in (os.getenv("PALTOOLS_DISABLED") or ""):gmatch("[^,]+") do
        assert(commands[name], "Unknown disabled command")
        disabled[name] = true
    end
    return {
        id = valid, owner = owner,
        allowed = function(id, key)
            return id == owner and commands[key] ~= nil and not disabled[key]
        end,
        -- Pinned capability bounds, one actor per spawn, signed numeric XP.
        limit = {item = 9999, level = 100, manual = 9999, xp = 2147483647, pals = 1},
    }
end
