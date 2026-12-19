-- SPDX-License-Identifier: AGPL-3.0-only
-- Manual, anonymous trial snapshot. Chat cannot initiate REST or engine calls.
local function read_counts()
    local root = os.getenv("PAL_ROOT")
    if not root or root == "" then return end
    local file = io.open(root .. "/.state/base-counts.txt", "r")
    if not file then return end
    local data = file:read(32769)
    file:close()
    if not data or #data > 32768 then return end
    local stamp, rows = data:match("^(%d+)\n(.+)$")
    if not stamp then return end
    local age = os.time() - tonumber(stamp)
    if age < 0 or age > 300 then return end
    local lines = {}
    for line in rows:gmatch("[^\n]+") do
        if #line > 140 or not line:match("^[%w_ /]+$") or #lines >= 201 then return end
        lines[#lines + 1] = line
    end
    if not lines[1] then return end
    return lines, ("World %ds ago "):format(age)
end

local unavailable = "Run the private trial snapshot importer first (expires in 5 min)."

return function(register)
    register("base.status", "!base.status", false, function(ctx, args)
        if #args > 0 then return ctx.reject("!base.status") end
        local lines, prefix = read_counts()
        if not lines then return ctx.reject(unavailable) end
        return ctx.reply(prefix .. lines[1])
    end)

    local usage = "!base.workers [page]"
    register("base.workers", usage, false, function(ctx, args)
        local page = tonumber((args[1] or "1"):match("^[1-9]%d?%d?$"))
        if #args > 1 or not page then return ctx.reject(usage) end
        local lines, prefix = read_counts()
        if not lines then return ctx.reject(unavailable) end
        local pages = #lines - 1
        if pages == 0 then return ctx.reply(prefix .. "No base workers observed.") end
        if page > pages then return ctx.reject("Last page is " .. pages) end
        return ctx.reply(prefix .. ("[%d/%d] "):format(page, pages) .. lines[page + 1])
    end)
end
