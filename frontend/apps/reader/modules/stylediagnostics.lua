-- Focused diagnostics for Papa_KoReader Rev.002 Style Tweaks.
-- Records only workflow events and Lua errors; never records book text.
local DataStorage = require("datastorage")
local Diagnostics = {}
local LOG_NAME = "rev002-diagnostics.log"

function Diagnostics.getLogPath()
    return DataStorage:getDataDir() .. "/" .. LOG_NAME
end

function Diagnostics.log(event, detail)
    local file, err = io.open(Diagnostics.getLogPath(), "a")
    if not file then return nil, err end
    file:write(os.date("%Y-%m-%d %H:%M:%S"), " | ", tostring(event),
        detail and (" | " .. tostring(detail)) or "", "\n")
    file:flush()
    file:close()
    return true
end

function Diagnostics.guard(stage, callback)
    return function(...)
        local args = { ... }
        Diagnostics.log("BEGIN", stage)
        local ok, result = xpcall(function()
            return callback(unpack(args))
        end, function(err)
            if debug and debug.traceback then
                return debug.traceback(tostring(err), 2)
            end
            return tostring(err)
        end)
        if ok then Diagnostics.log("OK", stage); return result end
        Diagnostics.log("LUA_ERROR", stage .. "\n" .. tostring(result))

        -- A UI callback must not let an editor error terminate the reader.
        -- Keep the full traceback in the diagnostics file and show the first
        -- error line so the user can report it without needing logcat.
        local detail = tostring(result)
        local summary = detail:match("^[^\\r\\n]+") or detail
        pcall(function()
            local UIManager = require("ui/uimanager")
            local InfoMessage = require("ui/widget/infomessage")
            UIManager:show(InfoMessage:new{
                text = _("CSS Style Editor error in %1:\\n%2\\n\\nFull details were saved to %3.")
                    :gsub("%%1", tostring(stage))
                    :gsub("%%2", summary)
                    :gsub("%%3", Diagnostics.getLogPath()),
            })
        end)
        return nil
    end
end

function Diagnostics.prepareChatParts(max_lines, max_bytes)
    max_lines, max_bytes = max_lines or 40, max_bytes or 5000
    local source, err = io.open(Diagnostics.getLogPath(), "r")
    if not source then return nil, err end
    local chunks, current, bytes = {}, {}, 0
    for line in source:lines() do
        local size = #line + 1
        if #current > 0 and (#current >= max_lines or bytes + size > max_bytes) then
            chunks[#chunks + 1] = table.concat(current, "\n") .. "\n"
            current, bytes = {}, 0
        end
        current[#current + 1], bytes = line, bytes + size
    end
    source:close()
    if #current > 0 then chunks[#chunks + 1] = table.concat(current, "\n") .. "\n" end
    local paths, directory = {}, DataStorage:getDataDir()
    for i, chunk in ipairs(chunks) do
        local path = string.format("%s/rev002-diagnostics-part-%02d.txt", directory, i)
        local file, write_err = io.open(path, "w")
        if not file then return nil, write_err end
        file:write(chunk); file:flush(); file:close()
        paths[#paths + 1] = path
    end
    return paths
end

return Diagnostics