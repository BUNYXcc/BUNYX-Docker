-- SPDX-License-Identifier: AGPL-3.0-only
-- BUNYX PalTools, isolated server-side trial. No new UE4SS hooks.
local boot = require("paltools.startup")
local dir = os.getenv("PALLADIUM_MODS_DIR") .. "/PalTools/"
local function load_module(name)
    boot.mark("module.loading " .. name)
    return assert(boot.sandboxed(dir .. name .. ".lua", _ENV))()
end
local online = require("paltools.online")
local catalog = load_module("catalog")
catalog.active = load_module("active")
local handlers = {}
local function register(key, usage, targeted, run)
    assert(not handlers[key])
    handlers[key] = {help = usage, targeted = targeted, run = run}
end
for _, module in ipairs({"grants", "pals", "player", "technology", "base", "search"}) do
    load_module(module)(register, catalog, load_module)
end
local policy = load_module("policy")(handlers)

local log = os.getenv("PAL_ROOT") .. "/logs/paltools.log"
local function audit(caller, key, target, status)
    local f = io.open(log, "a")
    if not f then return false end
    local ok = f:write(("%d %s %s %s %s\n"):format(os.time(), caller, key, target or "-", status))
    return f:close() and ok
end

-- Both channels supply plain tokens. The bridge cannot call raw capabilities.
local function dispatch(pal, caller, key, target, args, respond)
    if not policy.id(caller) or not handlers[key] then return end
    local function reject(text)
        audit(caller, key, target, "refused")
        respond("refused", text)
    end
    if not policy.allowed(caller, key) then return reject("Command disabled or permission denied.") end
    if not policy.id(target) or (target ~= caller and not online[target]) then
        return reject("Use @me, a unique online @Name or @PlayerUId.")
    end
    if not audit(caller, key, target, "request") then return reject("Audit unavailable.") end
    local ctx = {
        caller = caller, target = target, pal = pal, limit = policy.limit, reject = reject,
        reply = function(text)
            audit(caller, key, target, "reply")
            respond("reply", text)
        end,
        call = function(action, params, callback)
            pal.call(action, target, params, function(ok, err, data)
                audit(caller, key, target, ok and "ack" or "failed")
                callback(ok, err, data)
            end)
        end,
    }
    if not boot.protect("handler." .. key, handlers[key].run, ctx, args) then reject("Handler error. Inspect the trial before retrying.") end
end

return {
    name = "PalTools", version = "0.1.0", api = 1,
    commands = load_module("commands")(handlers, policy, online, catalog, dispatch),
    poll = load_module("bridge")(handlers, policy, online, dispatch),
}
