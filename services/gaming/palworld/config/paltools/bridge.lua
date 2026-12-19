-- SPDX-License-Identifier: AGPL-3.0-only
-- Dedicated directory capability. Never share PAL_ROOT or accept raw actions.
local quote = require("jsonlite").string
local allowed = {count=true, give=true, xp=true, ["pal.spawn"]=true, ["pal.give"]=true,
    ["pal.list"]=true, ["pal.inspect"]=true, ["tech.points"]=true,
    ["tech.ancient"]=true, heal=true, tp=true, god=true,
    ["base.status"]=true, ["base.workers"]=true}

local function publish(path, data)
    local temp = path .. ".tmp"
    local f = assert(io.open(temp, "w"))
    local wrote = f:write(data)
    assert(f:close() and wrote and os.rename(temp,path))
end

local function read(path)
    local f = io.open(path,"r")
    if not f then return "" end
    local data = f:read(1024)
    f:close()
    return data or ""
end

return function(handlers, policy, online, dispatch)
    if os.getenv("PALTOOLS_BRIDGE") ~= "/bridge" then return end
    local credential = read("/run/secrets/paltools"):match("^([0-9a-f]+)\n?$")
    -- A missing credential disables the mailbox alone. Chat stays independent.
    if not credential or #credential ~= 64 then return end
    local enabled = {}
    for key in pairs(allowed) do
        if policy.allowed(policy.owner,key) then enabled[#enabled+1] = quote(key) end
    end
    table.sort(enabled)
    local start, stamp, usage = os.time(), 0
    local function heartbeat(now)
        local players = {}
        for id, label in pairs(online) do
            if policy.id(id) then
                players[#players+1] = '{"id":' .. quote(id) .. ',"name":' .. quote(label) .. '}'
            end
        end
        -- cgroup v2 deltas. No host mounts, shell or Docker API.
        local next_usage = tonumber(read("/sys/fs/cgroup/cpu.stat"):match("usage_usec%s+(%d+)"))
        local memory = tonumber(read("/sys/fs/cgroup/memory.current"))
        local cpu = usage and next_usage and now > stamp and math.max(0,(next_usage-usage)/(now-stamp)/10000)
        usage, stamp = next_usage, now
        publish("/bridge/status.json", ('{"online":true,"timestamp":%d,"uptime":%d,"version":"1.1.0.106683","build":"27199143","ue4ss":"GH1","palladium":"4.27.6","paltools":"0.1.0","cpu":%s,"memory":%s,"players":[%s],"ownerId":%s,"enabled":[%s]}'):format(
            now, now-start, cpu and ("%.2f"):format(cpu) or "null", memory or "null",
            table.concat(players,","), quote(policy.owner), table.concat(enabled,",")))
    end

    return function(pal)
        local now = os.time()
        if now - stamp >= 3 then heartbeat(now) end
        local file = io.open("/bridge/next.req", "r")
        if not file then return end
        local data = file:read(513)
        file:close()
        -- Consume before dispatch. No automatic replay after a crash.
        if not os.remove("/bridge/next.req") or not data or #data > 512 then return end
        local supplied, request = data:match("^(%x+)\t(.+)$")
        if supplied ~= credential then return end
        local id, ts, owner, target, key, tail = request:match("^(%x+)\t(%d+)\t(%x+)\t(%x+)\t([%a%.]+)(.*)$")
        if not id or #id ~= 32 then return end
        local function result(status, text)
            publish("/bridge/result.json", '{"id":' .. quote(id) .. ',"status":' .. quote(status)
                .. ',"message":' .. quote(text) .. '}')
        end
        local function refuse()
            result("refused","Invalid, stale or unauthorized request.")
        end
        if #ts ~= 10 or tonumber(ts) < math.max(start, now-30) or tonumber(ts) > now
            or owner ~= policy.owner or not policy.id(target) or not online[target]
            or not allowed[key] or not handlers[key] then return refuse() end
        local args = {}
        for arg in tail:gmatch("\t([%w_]+)") do args[#args+1] = arg end
        if tail ~= (#args == 0 and "" or "\t"..table.concat(args,"\t")) then return refuse() end
        dispatch(pal,owner,key,target,args,result)
    end
end
