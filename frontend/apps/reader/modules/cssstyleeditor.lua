-- Source-preserving CSS patch helper for the visual style editor.
--
-- The editor never parses or reserializes the user's stylesheet. It owns only
-- explicitly marked blocks, one per schema group; all bytes outside those
-- blocks are retained verbatim (including duplicate selectors, comments,
-- malformed declarations, and properties unknown to the editor).

local CssStyleEditor = {}

local function marker(group_id, edge)
    return "/* " .. edge .. " KOReader CSS Style Editor: " .. group_id .. " */"
end

local function validateGroup(group)
    if type(group) ~= "table" or type(group.id) ~= "string"
            or not group.id:match("^[%w_%-]+$") then
        return false, "invalid CSS editor group"
    end
    if type(group.selectors) ~= "table" or #group.selectors == 0 then
        return false, "CSS editor group has no selectors"
    end
    if type(group.properties) ~= "table" then
        return false, "CSS editor group has no property list"
    end
    return true
end

local function countPlain(text, needle)
    local count, from = 0, 1
    while true do
        local first, last = text:find(needle, from, true)
        if not first then
            break
        end
        count = count + 1
        from = last + 1
    end
    return count
end

local function makeBlock(group, declarations)
    local lines = {
        marker(group.id, "BEGIN"),
        table.concat(group.selectors, ",\n") .. " {",
    }
    local count = 0
    for _, property in ipairs(group.properties) do
        local value = declarations[property]
        if value ~= nil and value ~= "" then
            if type(value) ~= "string" or value:find("[;{}\r\n]")
                    or value:find("*/", 1, true) then
                return nil, "invalid value for CSS property: " .. property
            end
            table.insert(lines, "    " .. property .. ": " .. value .. ";")
            count = count + 1
        end
    end
    if count == 0 then
        return ""
    end
    table.insert(lines, "}")
    table.insert(lines, marker(group.id, "END"))
    return table.concat(lines, "\n")
end

-- Returns updated_css, error_message. Empty declarations remove only this
-- editor-owned block. Properties not listed in the schema are never emitted.
function CssStyleEditor.updateGroup(css, group, declarations)
    if type(css) ~= "string" then
        return nil, "stylesheet content must be a string"
    end
    local valid, validation_error = validateGroup(group)
    if not valid then
        return nil, validation_error
    end
    if type(declarations) ~= "table" then
        return nil, "CSS declarations must be a table"
    end

    local allowed = {}
    for _, property in ipairs(group.properties) do
        allowed[property] = true
    end
    for property, value in pairs(declarations) do
        if not allowed[property] then
            return nil, "unsupported CSS property: " .. tostring(property)
        end
        if value ~= nil and value ~= "" and type(value) ~= "string" then
            return nil, "CSS property values must be strings"
        end
    end

    local block, block_error = makeBlock(group, declarations)
    if not block then
        return nil, block_error
    end

    local begin_marker = marker(group.id, "BEGIN")
    local end_marker = marker(group.id, "END")
    local begin_count = countPlain(css, begin_marker)
    local end_count = countPlain(css, end_marker)
    if begin_count ~= end_count or begin_count > 1 then
        return nil, "ambiguous or incomplete editor block; stylesheet left unchanged"
    end

    if begin_count == 1 then
        local first = css:find(begin_marker, 1, true)
        local last = css:find(end_marker, first + #begin_marker, true)
        if not last then
            return nil, "incomplete editor block; stylesheet left unchanged"
        end
        local after = last + #end_marker
        while css:sub(after, after) == "\r" or css:sub(after, after) == "\n" do
            after = after + 1
        end
        local before = first
        while before > 1 and (css:sub(before - 1, before - 1) == "\r"
                or css:sub(before - 1, before - 1) == "\n") do
            before = before - 1
        end
        local prefix = css:sub(1, before - 1)
        local suffix = css:sub(after)
        if block == "" then
            if prefix ~= "" and suffix ~= "" then
                return prefix .. "\n" .. suffix
            end
            return prefix .. suffix
        end
        local separator = prefix ~= "" and "\n" or ""
        local trailing = suffix ~= "" and "\n" or ""
        return prefix .. separator .. block .. trailing .. suffix
    end

    if block == "" then
        return css
    end
    local separator = (css == "" or css:sub(-1) == "\n") and "" or "\n"
    return css .. separator .. block .. "\n"
end

-- Read only this editor's marked block. Existing author CSS is intentionally
-- not guessed or parsed; it remains untouched until a user explicitly adds
-- an override through the editor.
function CssStyleEditor.readGroup(css, group)
    if type(css) ~= "string" then
        return nil, "stylesheet content must be a string"
    end
    local valid, validation_error = validateGroup(group)
    if not valid then
        return nil, validation_error
    end
    local begin_marker = marker(group.id, "BEGIN")
    local end_marker = marker(group.id, "END")
    local begin_count = countPlain(css, begin_marker)
    local end_count = countPlain(css, end_marker)
    if begin_count == 0 and end_count == 0 then
        return {}
    end
    if begin_count ~= 1 or end_count ~= 1 then
        return nil, "ambiguous or incomplete editor block"
    end
    local first = css:find(begin_marker, 1, true)
    local last = css:find(end_marker, first + #begin_marker, true)
    if not last then
        return nil, "incomplete editor block"
    end
    local body = css:sub(first + #begin_marker, last - 1)
    local allowed = {}
    for _, property in ipairs(group.properties) do
        allowed[property] = true
    end
    local declarations = {}
    for line in body:gmatch("[^\r\n]+") do
        local property, value = line:match("^%s*([%w%-]+)%s*:%s*(.-)%s*;%s*$")
        if property and allowed[property] then
            declarations[property] = value
        end
    end
    return declarations
end

return CssStyleEditor
