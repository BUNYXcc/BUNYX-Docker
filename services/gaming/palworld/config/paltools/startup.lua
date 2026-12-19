-- SPDX-License-Identifier: AGPL-3.0-only
-- Installed as Palladium/Scripts/main.lua in the PalTools trial only.
-- Do not depend on the framework, bridge or game objects to record entry.
local path = assert(os.getenv("PAL_ROOT")) .. "/logs/paltools-startup.log"
local function mark(stage)
    local file = io.open(path, "a")
    if file then
        file:write(os.time(), " ", stage, "\n")
        file:close()
    else
        print("[PalTools] Cannot write startup diagnostics")
    end
end
mark("lua.entry")
local seen = {}
local function once(stage)
    if not seen[stage] then
        seen[stage] = true
        mark(stage)
    end
end

-- Capture the stack before unwinding, including failures caught by Palladium.
-- Never dump locals, environment, player messages or mailbox contents.
local function trace(err)
    return debug.traceback(tostring(err), 2)
end
local function protect(stage, fn, ...)
    local ok, result = xpcall(fn, trace, ...)
    if not ok and not seen[stage .. ".failed"] then
        seen[stage .. ".failed"] = true
        mark(stage .. ".failed " .. result)
    end
    return ok, result
end

-- GH1's custom loadfile ignores its environment argument. Compile text
-- explicitly when Palladium supplies a sandbox for a module.
local function sandboxed(filename, env)
    local file, err = io.open(filename, "rb")
    if not file then return nil, err end
    local source, failure = file:read("a")
    file:close()
    if not source then return nil, failure end
    return load(source, "@" .. filename, "t", env)
end

local root = os.getenv("PALLADIUM_MODS_DIR")
local function adapters(caps, impl, online, ...)
    assert(type(online) == "table", "Missing Palladium presence table")
    package.loaded["paltools.online"] = online
    for _, action in ipairs({"player.message", "player.give_item", "pal.spawn"}) do
        assert(caps.actions[action] and type(impl[action]) == "function", "Missing capability " .. action)
    end
    mark("capabilities.ready")
    protect("owned", function(...)
        local names = {"world_pals","member","guid_hex","write_stats","stat_value","find_player_state"}
        for i, name in ipairs(names) do
            assert(type(select(i, ...)) == "function", "Missing " .. name)
        end
        -- GH1 custom_dofile returns the path BEFORE the chunk's results.
        -- Keep loading, evaluating and invoking the factory separate.
        local chunk = assert(loadfile(root .. "/PalTools/owned.lua"))
        local install = chunk()
        assert(type(install) == "function", "Expected owned adapter factory")
        install(caps, impl, ...)
        mark("owned.ready")
    end, ...)
end

local function registered(mod)
    if not mod or not mod.ok then
        mark("module.failed " .. tostring(mod and mod.error or "PalTools not discovered"))
        return
    end
    for _, word in ipairs({"!help", "!give", "!pal.spawn", "!xp"}) do
        assert(type(mod.mod.commands[word].run) == "function", "Missing " .. word)
    end
    mark("commands.ready")
    mark(mod.mod.poll and "mailbox.ready" or
        (os.getenv("PALTOOLS_BRIDGE") == "/bridge" and "mailbox.unavailable" or "mailbox.disabled"))
end

local function poll(mod)
    once("dispatch.tick")
    if mod and mod.ok and mod.mod.poll and protect("mailbox.poll", mod.mod.poll, mod.pal) then
        once("mailbox.polled")
    end
end

package.loaded["paltools.startup"] = {
    mark = mark, once = once, protect = protect, sandboxed = sandboxed,
    adapters = adapters, registered = registered, poll = poll,
}
local ok, err = protect("bootstrap", function()
    mark("palladium.loading")
    local main = assert(loadfile(root .. "/Palladium/Scripts/palladium.lua"))
    main()
    mark("palladium.returned")
end)
if not ok then error(err, 0) end
