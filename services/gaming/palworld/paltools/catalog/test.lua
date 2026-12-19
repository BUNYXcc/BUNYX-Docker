-- Run from the module directory with Lua 5.4. No game or network needed.
local catalog = dofile("config/paltools/catalog.lua")
catalog.active = dofile("config/paltools/active.lua")
for kind, count in pairs({item = 2466, pal = 753, passive = 88, active = 384}) do
    local n = 0
    for id, label in pairs(catalog[kind]) do
        assert(#id + #label <= 110, "Result too long for a three-record page")
        n = n + 1
    end
    assert(n == count, kind)
end
local handler
dofile("config/paltools/search.lua")(function(name, _, targeted, callback)
    assert(name == "search" and not targeted)
    handler = callback
end, catalog)
local ctx = {reply = function(text) return text end, reject = function() return false end}
local function run(...) return handler(ctx, {...}) end
local first = run("item", "sphere")
assert(first:find("PalSphere (Pal Sphere)", 1, true))
assert(run("item", "sphere", "#2") ~= first)
assert(run("item", "Pal", "Sphere"):find("] PalSphere (Pal Sphere)", 1, true))
assert(run("pal", "lamball"):find("] SheepBall (Lamball)", 1, true))
assert(run("passive", "Artisan"):find("CraftSpeed_up2 (Artisan)", 1, true))
assert(run("passive", "RARE"):find("Rare (Lucky)", 1, true))
assert(run("active", "roly", "poly"):find("Unique_SheepBall_Roll (Roly Poly)", 1, true))
assert(run("pal", ".*"):match("^No match"))
assert(not run("other", "sphere"))
assert(not run("pal", "Lamball", "#2"))
assert(not run("pal", "#0"))
assert(not run("pal", "x"))
assert(not run("item", string.rep("a", 65)))
print("Catalog checks passed")
