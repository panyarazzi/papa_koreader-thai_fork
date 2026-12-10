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

local function hasInvalidUnitlessLength(property, value)
    if property ~= "text-indent" then
        return false
    end
    local numeric = value:gsub("%s*!important%s*$", "")
    if not numeric:match("^[%+%-]?%d*%.?%d+$") then
        return false
    end
    return tonumber(numeric) ~= 0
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
            if type(value) ~= "string" or value:find("[;{}]")
                    or value:find("[\r\n]") or value:find("/*", 1, true)
                    or value:find("*/", 1, true) then
                return nil, "invalid value for CSS property: " .. property
            end
            if hasInvalidUnitlessLength(property, value) then
                return nil, property .. " requires a CSS length unit (for example, 2em or 24px)"
            end
            -- Visual editor declarations are explicit overrides and must win
            -- over EPUB declarations that commonly use !important.
            local css_value = value
            if not css_value:match("!important%s*$") then
                css_value = css_value .. " !important"
            end
            table.insert(lines, "    " .. property .. ": " .. css_value .. ";")
            count = count + 1
        end
    end
    if count == 0 then
        return ""
    end
    table.insert(lines, "}")
    table.insert(lines, marker(group.id, "END"))
    return table.concat(lines, "\n") .. "\n"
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
        if css:sub(after, after + 1) == "\r\n" then
            after = after + 2
        elseif css:sub(after, after) == "\n" then
            after = after + 1
        end
        local prefix = css:sub(1, first - 1)
        local suffix = css:sub(after)
        if block == "" then
            return prefix .. suffix
        end
        return prefix .. block .. suffix
    end

    if block == "" then
        return css
    end
    -- Keep the generated marker on its own line even when the original file
    -- has no trailing newline. Do not normalize any existing source bytes.
    local separator = (css ~= "" and not css:match("[\r\n]$")) and "\n" or ""
    return css .. separator .. block
end

-- Read declarations from existing author rules without modifying the source.
-- This is deliberately a read-only, conservative scanner: it handles ordinary
-- rule blocks and declaration separators while ignoring braces/semicolons in
-- comments, strings, and parenthesized values.
local function stripComments(text)
    local result = {}
    local i, quote, escaped, comment = 1, nil, false, false
    while i <= #text do
        local c, nextc = text:sub(i, i), text:sub(i + 1, i + 1)
        if comment then
            if c == "*" and nextc == "/" then
                comment = false
                result[#result + 1] = " "
                i = i + 1
            end
        elseif quote then
            result[#result + 1] = c
            if escaped then
                escaped = false
            elseif c == "\\" then
                escaped = true
            elseif c == quote then
                quote = nil
            end
        elseif c == "/" and nextc == "*" then
            comment = true
            i = i + 1
        else
            result[#result + 1] = c
            if c == '"' or c == "'" then
                quote = c
            end
        end
        i = i + 1
    end
    return table.concat(result)
end

local function splitDeclarations(body)
    local result = {}
    local start, quote, escaped, depth, comment = 1, nil, false, 0, false
    local i = 1
    while i <= #body do
        local c, nextc = body:sub(i, i), body:sub(i + 1, i + 1)
        if comment then
            if c == "*" and nextc == "/" then comment = false; i = i + 1 end
        elseif quote then
            if escaped then escaped = false
            elseif c == "\\" then escaped = true
            elseif c == quote then quote = nil end
        elseif c == "/" and nextc == "*" then
            comment = true; i = i + 1
        elseif c == '"' or c == "'" then quote = c
        elseif c == "(" then depth = depth + 1
        elseif c == ")" and depth > 0 then depth = depth - 1
        elseif c == ";" and depth == 0 then
            local part = stripComments(body:sub(start, i - 1))
            local property, value = part:match("^%s*([%w%-]+)%s*:%s*(.-)%s*$")
            if property and value ~= "" then result[property:lower()] = value end
            start = i + 1
        end
        i = i + 1
    end
    local part = stripComments(body:sub(start))
    local property, value = part:match("^%s*([%w%-]+)%s*:%s*(.-)%s*$")
    if property and value ~= "" then result[property:lower()] = value end
    return result
end

local function readAuthorDeclarations(css, group)
    local wanted = {}
    for _, selector in ipairs(group.selectors) do
        wanted[selector:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")] = true
    end
    local declarations = {}
    local i, length, quote, escaped, comment = 1, #css, nil, false, false
    while i <= length do
        local c, nextc = css:sub(i, i), css:sub(i + 1, i + 1)
        if comment then
            if c == "*" and nextc == "/" then comment = false; i = i + 1 end
        elseif quote then
            if escaped then escaped = false
            elseif c == "\\" then escaped = true
            elseif c == quote then quote = nil end
        elseif c == "/" and nextc == "*" then comment = true; i = i + 1
        elseif c == '"' or c == "'" then quote = c
        elseif c == "{" then
            local selector_start = i - 1
            while selector_start > 0 and css:sub(selector_start, selector_start):match("%s") do selector_start = selector_start - 1 end
            while selector_start > 0 and css:sub(selector_start, selector_start) ~= "}" and css:sub(selector_start, selector_start) ~= "{" do selector_start = selector_start - 1 end
            local prelude = stripComments(css:sub(selector_start + 1, i - 1))
            local matched = false
            for selector in prelude:gmatch("([^,]+)") do
                selector = selector:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
                if wanted[selector] then matched = true; break end
            end
            local j, q, esc, dep, comm = i + 1, nil, false, 0, false
            while j <= length do
                local d, n = css:sub(j, j), css:sub(j + 1, j + 1)
                if comm then
                    if d == "*" and n == "/" then comm = false; j = j + 1 end
                elseif q then
                    if esc then esc = false elseif d == "\\" then esc = true elseif d == q then q = nil end
                elseif d == "/" and n == "*" then comm = true; j = j + 1
                elseif d == '"' or d == "'" then q = d
                elseif d == "{" then dep = dep + 1
                elseif d == "}" then
                    if dep == 0 then break else dep = dep - 1 end
                end
                j = j + 1
            end
            if j > length then break end
            if matched then
                local found = splitDeclarations(css:sub(i + 1, j - 1))
                for property, value in pairs(found) do
                    declarations[property] = value
                end
            end
            i = j
        end
        i = i + 1
    end
    local allowed, filtered = {}, {}
    for _, property in ipairs(group.properties) do allowed[property] = true end
    for property, value in pairs(declarations) do
        if allowed[property] then
            if property == "font-family" then
                filtered[property] = value:gsub("%s*!important%s*$", "")
            else
                filtered[property] = value
            end
        end
    end
    return filtered
end

-- Prefer this editor's explicitly marked block when present. Otherwise read
-- supported declarations from matching author rules without rewriting them.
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
        return readAuthorDeclarations(css, group)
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
            -- Font-family is consumed by the font picker as a family name,
            -- so remove the override flag from that UI value. Other properties
            -- retain their exact value, including !important, for round-tripping.
            if property == "font-family" then
                declarations[property] = value:gsub("%s*!important%s*$", "")
            else
                declarations[property] = value
            end
        end
    end
    return declarations
end

return CssStyleEditor
