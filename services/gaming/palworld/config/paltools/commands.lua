-- SPDX-License-Identifier: AGPL-3.0-only
local aliases = {g="give", pg="pal.give", ps="pal.spawn", si="search", sp="search", ss="search"}
local searches = {si="item", sp="pal", ss="passive"}
local function category(key)
    if key == "give" or key == "count" or key == "search" then return "items" end
    return key:match("^([^.]+)%.") or "player"
end

local function help(handlers, policy, who, rest)
    local topic, page = rest:lower():match("^%s*!?([%w%.]*)%s*(%d*)%s*$")
    if not topic then return "Usage: !help pal 2" end
    if topic == "source" then return "AGPLv3 source: github.com/BUNYXcc/BUNYX-Docker/tree/feat/palworld/services/gaming/palworld" end
    if who ~= policy.owner then return "Owner commands only. !help source (AGPLv3)" end
    if topic == "" then return "!help pal / player / tech / items / base / source | !g Wood 1000 | !ps Lamball 5 | !xp 1000" end
    local key = aliases[topic] or topic
    if policy.allowed(who, key) then return handlers[key].help .. " (default @me)" end
    local lines = {}
    for name, handler in pairs(handlers) do
        if category(name) == topic and policy.allowed(who, name) then
            lines[#lines+1] = handler.help:gsub("@player", "[@me]")
        end
    end
    table.sort(lines)
    local pages = math.ceil(#lines / 3)
    page = tonumber(page) or 1
    if page < 1 or page > pages then return "No enabled entries. Try !help or !help pal 1." end
    return ("[%d/%d] "):format(page, pages) .. table.concat(lines," | ",page*3-2,math.min(#lines,page*3))
end

local function identify(rows, text)
    if rows[text] then return text end
    text = text:lower()
    local match, ambiguous
    for id, label in pairs(rows) do
        if id:lower() == text then return id end
        if label:lower() == text and not id:lower():match("^quest_") then
            if match then ambiguous = true end
            match = id
        end
    end
    if not ambiguous then return match end
end

return function(handlers, policy, online, catalog, dispatch)
    local function resolve(token)
        if token == "@me" then return policy.owner end
        local name = token:sub(2)
        if policy.id(name) then return online[name:upper()] and name:upper() end
        local match
        for id, label in pairs(online) do
            if label:lower() == name:lower() then
                if match then return end
                match = id
            end
        end
        return match
    end
    local function chat(word, key, handler)
        return {help = handler.help, run = function(event, rest, pal)
            local who = event.subject.id
            local function respond(_, text) pal.player.message(who, {text = text}) end
            local target, args = who, {}
            if who == policy.owner and #rest <= 512 and not rest:find("%c") then
                if searches[word] then args[1] = searches[word] end
                for token in rest:gmatch("%S+") do args[#args+1] = token end
                if handler.targeted and (args[1] or ""):sub(1,1) == "@" then
                    target = resolve(table.remove(args, 1))
                end
                if key == "give" or key == "pal.spawn" or key == "pal.give" then
                    if #args >= 2 then
                        local kind = key == "give" and "item" or "pal"
                        local id = identify(catalog[kind], table.concat(args," ",1,#args-1))
                        if not id then return respond(nil, "Unknown or ambiguous name. Use !search " .. kind .. " and an exact ID.") end
                        args = {id,args[#args]}
                    end
                elseif key == "count" then
                    args = {identify(catalog.item, table.concat(args, " "))}
                elseif key == "pal.passive" and #args >= 3 then
                    args = {args[1],args[2],identify(catalog.passive,table.concat(args," ",3))}
                end
            elseif who == policy.owner then
                return respond(nil,handler.help)
            end
            dispatch(pal, who, key, target, args, respond)
        end}
    end

    local words = {}
    for key, handler in pairs(handlers) do words["!"..key] = chat(key,key,handler) end
    for alias, key in pairs(aliases) do words["!"..alias] = chat(alias,key,assert(handlers[key])) end
    words["!help"] = {help = "!help [category] [page]", run = function(event, rest, pal)
        local who = event.subject.id
        pal.player.message(who,{text=help(handlers,policy,who,rest)})
    end}
    return words
end
