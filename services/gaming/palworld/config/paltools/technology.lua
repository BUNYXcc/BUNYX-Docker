-- SPDX-License-Identifier: AGPL-3.0-only
-- Use a row name returned by the target's server data, never construct an
-- arbitrary FName from chat. Normal game prerequisites and costs apply.
local function request(target, row)
    local data = require("paltools.technology")(target)
    if not data then return "No verified technology owner." end
    local rows = data:GetRecipeTechnologyRowNameArray(true)
    local count = rows:GetArrayNum()
    assert(count >= 1 and count <= 4096)
    for i = 1, count do
        local name = rows[i]
        if name:ToString() == row then
            if data:IsDeniedTechnology(name) ~= false or data:IsUnlockRecipeTechnology(name) ~= false
                or data:IsUnlockableRecipeTechnology(name) ~= true then
                return "Denied, already unlocked or ineligible."
            end
            data:RequestUnlockRecipeTechnology(name)
            return "Unlock requested. Check recipe and point balances before retrying."
        end
    end
    return "No matching technology row."
end

return function(register)
    register("tech.unlock", "!tech.unlock @player recipeID spend", true, function(ctx, args)
        if #args ~= 2 or args[2] ~= "spend"
            or #args[1] > 64 or not args[1]:match("^[%w_]+$") or args[1] == "None" then
            return ctx.reject("Use !tech.unlock @player recipeID spend. This can spend their points.")
        end
        if type(ExecuteInGameThread) ~= "function" then return ctx.reject("Game thread unavailable.") end
        ExecuteInGameThread(function()
            local ok, result = pcall(request, ctx.target, args[1])
            ctx.reply(ok and result or "Technology API unconfirmed. Check before retrying.")
        end)
    end)
end
