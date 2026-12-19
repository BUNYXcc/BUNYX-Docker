-- SPDX-License-Identifier: AGPL-3.0-only
-- Literal matches only. Never substitute a display name into a grant.
local usage = "!search item|pal|passive|active query [#page]"
local page_size = 3

local function rank(id, name, query)
    id, name = id:lower(), name:lower()
    if id == query then return 1 end
    if name == query then return 2 end
    local at = id:find(query, 1, true)
    local label = name:find(query, 1, true)
    if name:sub(-(#query + 1)) == " " .. query then return 3 end
    if at == 1 or label == 1 then return 4 end
    if at or label then return 5 end
end

return function(register, catalog)
    register("search", usage, false, function(ctx, args)
        local kind = (args[1] or ""):lower()
        local rows = catalog[kind]
        if not rows or #args < 2 then return ctx.reject(usage) end
        local last, page = #args, 1
        if args[last]:sub(1, 1) == "#" then
            page = tonumber(args[last]:match("^#([1-9]%d?%d?)$"))
            if not page then return ctx.reject(usage) end
            last = last - 1
        end
        local query = table.concat(args, " ", 2, last):lower()
        if #query < 2 or #query > 64 then return ctx.reject(usage) end

        local hits = {}
        for id, label in pairs(rows) do
            local score = rank(id, label, query)
            if score then hits[#hits + 1] = { id = id, score = score } end
        end
        if #hits == 0 then return ctx.reply("No match in the pinned catalog.") end
        local pages = math.ceil(#hits / page_size)
        if page > pages then return ctx.reject("Last page is #" .. pages) end
        table.sort(hits, function(a, b)
            if a.score ~= b.score then return a.score < b.score end
            if #a.id ~= #b.id then return #a.id < #b.id end
            return a.id < b.id
        end)
        local out = {}
        for index = (page - 1) * page_size + 1, math.min(#hits, page * page_size) do
            local id = hits[index].id
            local label = rows[id]
            -- Skip unresolved localization markup in the source catalog.
            out[#out + 1] = (label == "-" or label:find("<", 1, true)) and id or (id .. " (" .. label .. ")")
        end
        return ctx.reply(("[%d/%d] %s"):format(page, pages, table.concat(out, " | ")))
    end)
end
