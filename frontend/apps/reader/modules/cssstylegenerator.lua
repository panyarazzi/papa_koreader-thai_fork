-- Font-based CSS generator for user Style Tweaks.
-- This module serializes a parameter model into a predictable stylesheet.
-- Its limited reader extracts only known selector/property pairs from existing
-- CSS; edits are appended as overrides so unrelated rules remain untouched.

local _ = require("gettext")

local Generator = {}

Generator.FORMAT_ID = "papa-koreader-font-style"
Generator.FORMAT_VERSION = 2

-- Selector order follows the typography structure already used by the
-- Papa_KoReader style controls. Values are supplied by the UI, never defaults.
Generator.groups = {
    {
        id = "body",
        title = _("Body"),
        selectors = { "body" },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-align", "text-align-last", "word-break", "hyphens" },
    },
    {
        id = "headings",
        title = _("Headings"),
        selectors = { "h1", "h2", "h3", "h4", "h5", "h6" },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-align", "text-align-last" },
    },
    {
        id = "paragraph",
        title = _("Paragraphs"),
        selectors = { "p:not(.strong):not(.em)", ".body-text", ".p-body-text" },
        parse_selectors = { "p" },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "margin-top", "margin-bottom", "text-align", "text-align-last", "word-break", "hyphens" },
    },
    {
        id = "strong_paragraph",
        title = _("Bold Paragraphs"),
        selectors = { "p.strong" },
        -- Paragraph-level strong text follows the book's own paragraph layout;
        -- first-line indentation is intentionally not exposed for this selector.
        properties = { "font-family", "font-weight", "font-size", "line-height" },
    },
    {
        id = "em_paragraph",
        title = _("Italic Paragraphs"),
        selectors = { "p.em" },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent" },
    },
    {
        id = "inline_strong",
        title = _("Bold Text"),
        selectors = { "strong" },
        properties = { "font-family", "font-weight" },
    },
    {
        id = "inline_em",
        title = _("Italic Text"),
        selectors = { "em" },
        properties = { "font-family", "font-weight" },
    },
    {
        id = "blockquote",
        title = _("Blockquotes"),
        selectors = { "blockquote" },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "text-align", "text-align-last", "background-color", "padding", "margin", "box-sizing" },
    },
    {
        id = "blockquote_paragraph",
        title = _("Blockquote Paragraphs"),
        selectors = { "blockquote p:not(.strong):not(.em):not(.center)", "blockquote span:not(.bracket-text)", "blockquote div:not(.center)" },
        parse_selectors = { "blockquote p" },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "margin-top", "margin-bottom" },
    },
    {
        id = "blockquote_strong_paragraph",
        title = _("Bold Paragraphs in Blockquotes"),
        selectors = { "blockquote p.strong" },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "margin-top", "margin-bottom" },
    },
    {
        id = "blockquote_em_paragraph",
        title = _("Italic Paragraphs in Blockquotes"),
        selectors = { "blockquote p.em" },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "margin-top", "margin-bottom" },
    },
    {
        id = "blockquote_inline_strong",
        title = _("Bold Text in Blockquotes"),
        selectors = { "blockquote strong" },
        properties = { "font-family", "font-weight" },
    },
    {
        id = "blockquote_inline_em",
        title = _("Italic Text in Blockquotes"),
        selectors = { "blockquote em" },
        properties = { "font-family", "font-weight" },
    },
    {
        id = "chapter_titles",
        title = _("Chapter Titles"),
        selectors = { ".chapter-title", ".chapter_title", ".chapter-heading", ".chapter_heading", ".chaptertitle", ".chapterTitle" },
        properties = { "text-align", "text-align-last", "text-indent", "margin-top", "margin-bottom" },
    },
    {
        id = "chapter_numbers",
        title = _("Chapter Numbers and Labels"),
        selectors = { ".chapter-number", ".chapter_number", ".chapter-no", ".chapter_no", ".chap-number", ".chap_no" },
        properties = { "text-align", "text-align-last", "text-indent", "margin-top", "margin-bottom" },
    },
    {
        id = "centered",
        title = _("Centered Text"),
        selectors = { ".center", "p.center", "div.center", "center" },
        properties = { "text-align", "text-align-last", "text-indent" },
    },
    {
        id = "images",
        title = _("Images and Illustrations"),
        selectors = { "img", "svg" },
        properties = { "display", "max-width", "height", "margin-left", "margin-right" },
    },
    {
        id = "centered_images",
        title = _("Centered Images and Chapter Banners"),
        selectors = { ".center img", "p.center img", "div.center img", "center img", ".chapter-banner img", ".chapter_banner img", ".chapter-image img", ".chapter_image img", ".banner img" },
        properties = { "display", "max-width", "height", "margin-left", "margin-right" },
    },
    {
        id = "chapter_separators",
        title = _("Chapter Separators and Scene Breaks"),
        selectors = { "hr", ".separator", ".divider", ".chapter-separator", ".chapter_separator", ".scene-break", ".scene_break" },
        properties = { "display", "text-align", "text-align-last", "margin", "margin-top", "margin-bottom", "max-width" },
    },
    {
        id = "separator_images",
        title = _("Image Chapter Separators"),
        selectors = { ".separator img", ".divider img", ".chapter-separator img", ".chapter_separator img", ".scene-break img", ".scene_break img" },
        properties = { "display", "max-width", "height", "margin-left", "margin-right" },
    },
    {
        id = "bracket_text",
        title = _("Bracket Text"),
        selectors = { "span.bracket-text" },
        properties = { "font-family", "font-weight", "font-size", "background-color", "display", "box-shadow" },
    },
}

local function validValue(value)
    return type(value) == "string"
        and value ~= ""
        and not value:find("[;{}]")
        and not value:find("[%z\1-\31\127]")
        and not value:find("/*", 1, true)
        and not value:find("*/", 1, true)
end

local function isLength(value)
    return value == "0"
        or value:match("^[%+%-]?%d*%.?%d+([%%a-zA-Z]+)$") ~= nil
end

local splitFamilyList

local function validateProperty(property, value)
    if not validValue(value) then
        return nil, _("Invalid value for ") .. property
    end
    value = value:gsub("%s*!important%s*$", "")
    local lower = value:lower()
    if lower == "inherit" or lower == "initial" or lower == "unset"
        or lower == "revert" or lower == "revert-layer" then
        return true
    end
    if property == "font-family" then
        for _, family in ipairs(splitFamilyList(value)) do
            if family:match("^%s*$") then
                return nil, _("Font family names cannot be empty.")
            end
        end
        return true
    elseif property == "background-color" or property == "box-shadow" then
        return true
    elseif property == "font-weight" then
        local weight = tonumber(value)
        if lower == "normal" or lower == "bold" or lower == "bolder" or lower == "lighter"
            or (weight and weight >= 1 and weight <= 1000) then
            return true
        end
    elseif property == "font-size" then
        if lower == "xx-small" or lower == "x-small" or lower == "small"
            or lower == "medium" or lower == "large" or lower == "x-large"
            or lower == "xx-large" or lower == "smaller" or lower == "larger"
            or isLength(value) then
            return true
        end
    elseif property == "line-height" then
        if lower == "normal" or tonumber(value) ~= nil or isLength(value) then
            return true
        end
    elseif property == "text-indent" or property == "margin-top" or property == "margin-bottom"
        or property == "max-width" or property == "height"
        or property == "margin-left" or property == "margin-right" then
        if (property == "margin-top" or property == "margin-bottom" or property == "margin-left"
            or property == "margin-right" or property == "height") and lower == "auto" then
            return true
        end
        if isLength(value) then return true end
    elseif property == "margin" or property == "padding" then
        if lower == "auto" then return true end
        local count = 0
        for part in value:gmatch("%S+") do
            count = count + 1
            if not isLength(part) and not (property == "margin" and part:lower() == "auto") then
                return nil, _("Use CSS lengths for ") .. property .. _(", for example 0 1em.")
            end
        end
        if count >= 1 and count <= 4 then return true end
    elseif property == "text-align" or property == "text-align-last" then
        if lower == "left" or lower == "right" or lower == "center"
            or lower == "justify" or lower == "start" or lower == "end" then
            return true
        end
    elseif property == "word-break" then
        if lower == "normal" or lower == "break-all" or lower == "keep-all" or lower == "break-word" then
            return true
        end
    elseif property == "hyphens" then
        if lower == "none" or lower == "manual" or lower == "auto" then return true end
    elseif property == "display" then
        if lower == "block" or lower == "inline" or lower == "inline-block"
            or lower == "none" or lower == "flex" or lower == "grid" then
            return true
        end
    elseif property == "box-sizing" then
        if lower == "content-box" or lower == "border-box" then return true end
    else
        -- Other fixed-template properties still accept one safe CSS value;
        -- declaration delimiters and comment syntax were rejected above.
        return true
    end
    return nil, _("Invalid CSS value for ") .. property
end

Generator.validateProperty = validateProperty

splitFamilyList = function(value)
    local parts, current = {}, {}
    local quote, escaped = nil, false
    for i = 1, #value do
        local char = value:sub(i, i)
        if escaped then
            current[#current + 1] = char
            escaped = false
        elseif quote and char == "\\" then
            current[#current + 1] = char
            escaped = true
        elseif quote then
            current[#current + 1] = char
            if char == quote then quote = nil end
        elseif char == "'" or char == '"' then
            current[#current + 1] = char
            quote = char
        elseif char == "," then
            parts[#parts + 1] = table.concat(current)
            current = {}
        else
            current[#current + 1] = char
        end
    end
    parts[#parts + 1] = table.concat(current)
    return parts
end

local generic_families = {
    serif = true, ["sans-serif"] = true, monospace = true,
    cursive = true, fantasy = true, ["system-ui"] = true,
    ["ui-serif"] = true, ["ui-sans-serif"] = true,
    ["ui-monospace"] = true, ["ui-rounded"] = true,
    emoji = true, math = true, fangsong = true,
}

local function quoteFamily(value)
    if not value or value == "" then return nil end
    local result = {}
    for _, part in ipairs(splitFamilyList(value)) do
        part = part:match("^%s*(.-)%s*$")
        if part:match("^(['\"]).*%1$") or generic_families[part:lower()] then
            result[#result + 1] = part
        else
            result[#result + 1] = '"' .. part:gsub("\\", "\\\\"):gsub('"', '\\"') .. '"'
        end
    end
    return table.concat(result, ", ")
end

local function unquoteFamily(value)
    local result = {}
    for _, part in ipairs(splitFamilyList(value)) do
        part = part:match("^%s*(.-)%s*$")
        local quote = part:sub(1, 1)
        if (quote == "'" or quote == '"') and part:sub(-1) == quote then
            part = part:sub(2, -2)
        end
        result[#result + 1] = part
    end
    return table.concat(result, ", ")
end

function Generator.getGroup(group_id)
    for _, group in ipairs(Generator.groups) do
        if group.id == group_id then return group end
    end
end

local legacy_strong_em_group = {
    id = "strong_em_paragraphs",
    title = _("Bold / Italic Paragraphs"),
    selectors = { "p.strong", "p.em" },
    properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent" },
}

-- Read the last declaration found for each supported selector/property.
-- This intentionally leaves the source stylesheet untouched; edits are written
-- as a marked override block so unsupported rules and comments are preserved.
function Generator.parse(css)
    local parameters = {}
    for _, group in ipairs(Generator.groups) do
        parameters[group.id] = {}
    end
    if type(css) ~= "string" then return parameters end

    local clean = css:gsub("/%*.-%*/", function(comment)
        return comment:gsub("[^\n]", " ")
    end)
    local pos = 1
    while pos <= #clean do
        local open = clean:find("{", pos, true)
        if not open then break end
        local close = clean:find("}", open + 1, true)
        if not close then break end
        local selectors = clean:sub(pos, open - 1):match("^%s*(.-)%s*$") or ""
        local body = clean:sub(open + 1, close - 1)
        if selectors ~= "" and not selectors:match("^@") then
            local selector_set = {}
            for selector in selectors:gmatch("[^,]+") do
                selector = selector:match("^%s*(.-)%s*$")
                selector_set[selector] = true
            end
            local matched = {}
            for _, group in ipairs(Generator.groups) do
                for _, selector in ipairs(group.selectors) do
                    if selector_set[selector] then
                        matched[group.id] = true
                        break
                    end
                end
                if not matched[group.id] then
                    for _, selector in ipairs(group.parse_selectors or {}) do
                        if selector_set[selector] then
                            matched[group.id] = true
                            break
                        end
                    end
                end
            end
            if next(matched) then
                for declaration in body:gmatch("([^;]+)") do
                    local property, value = declaration:match("^%s*([%w%-]+)%s*:%s*(.-)%s*$")
                    if property and value and value ~= "" then
                        value = value:gsub("%s*!important%s*$", "")
                        if property == "font-family" then
                            value = unquoteFamily(value)
                        end
                        for group_id in pairs(matched) do
                            local group = Generator.getGroup(group_id)
                            for _, allowed in ipairs(group.properties) do
                                if allowed == property then
                                    parameters[group_id][property] = value
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
        pos = close + 1
    end
    return parameters
end

function Generator.getDefaultFilename(parameters)
    local family = parameters and (
        (parameters.paragraph and parameters.paragraph["font-family"])
        or (parameters.body and parameters.body["font-family"])
        or (parameters.headings and parameters.headings["font-family"])
    )
    if not family or family == "" then return nil end
    family = splitFamilyList(family)[1] or family
    family = family:match("^%s*(.-)%s*$")
    local quote = family:sub(1, 1)
    if (quote == "'" or quote == '"') and family:sub(-1) == quote then
        family = family:sub(2, -2)
    end
    family = family:gsub("[/\\:%*%?\"<>|]", "_")
    if family == "" then return nil end
    return family .. ".css"
end

function Generator.build(parameters, cleared)
    if type(parameters) ~= "table" then
        return nil, _("Style parameters are missing.")
    end
    local lines = {
        "/* " .. Generator.FORMAT_ID .. " v" .. Generator.FORMAT_VERSION .. " */",
        "/* Generated by Papa_KoReader Font-based CSS Generator. */",
        "",
    }
    -- Keep CSS output order compatible with earlier generated stylesheets.
    -- The on-screen editor order remains Generator.groups (Body first).
    local build_groups = {}
    if parameters.strong_em_paragraphs then
        table.insert(build_groups, legacy_strong_em_group)
    end
    local build_order = {
        "strong_paragraph", "em_paragraph", "body", "headings", "paragraph",
        "inline_strong", "inline_em", "blockquote", "blockquote_paragraph",
        "blockquote_strong_paragraph", "blockquote_em_paragraph",
        "blockquote_inline_strong", "blockquote_inline_em", "centered",
        "chapter_titles", "chapter_numbers", "images", "centered_images",
        "chapter_separators", "separator_images", "bracket_text",
    }
    for _, group_id in ipairs(build_order) do
        local group = Generator.getGroup(group_id)
        if group then table.insert(build_groups, group) end
    end
    for _, group in ipairs(build_groups) do
        local values = parameters[group.id] or {}
        local declarations = {}
        for _, property in ipairs(group.properties) do
            local value = values[property]
            if (value == nil or value == "") and cleared and cleared[group.id] and cleared[group.id][property] then
                value = "unset"
            end
            if value ~= nil and value ~= "" then
                local valid, validation_error
                if value == "unset" then
                    valid = true
                else
                    valid, validation_error = validateProperty(property, value)
                end
                if not valid then
                    return nil, validation_error
                end
                if property == "font-family" then
                    value = quoteFamily(value)
                end
                if property == "text-indent" and value:match("^[%+%-]?%d*%.?%d+$") and tonumber(value) ~= 0 then
                    return nil, _("text-indent needs a CSS unit, for example 2em.")
                end
                if not value:match("!important%s*$") then
                    value = value .. " !important"
                end
                declarations[#declarations + 1] = "    " .. property .. ": " .. value .. ";"
            end
        end
        if #declarations > 0 then
            lines[#lines + 1] = "/* PAPA_GENERATOR_GROUP_LABEL:" .. group.id .. " */"
            if group.id == "inline_em" or group.id == "blockquote_inline_em" then
                lines[#lines + 1] = "/* Preserve original EPUB italic styling. Do not force font-style. */"
            end
            lines[#lines + 1] = "/* BEGIN PAPA_GENERATOR_GROUP:" .. group.id .. " */"
            lines[#lines + 1] = table.concat(group.selectors, ",\n") .. " {"
            for _, declaration in ipairs(declarations) do
                lines[#lines + 1] = declaration
            end
            lines[#lines + 1] = "}"
            lines[#lines + 1] = "/* END PAPA_GENERATOR_GROUP:" .. group.id .. " */"
            lines[#lines + 1] = ""
        end
    end
    return table.concat(lines, "\n")
end

-- Strictly recognizes the generator's own format. It does not attempt to
-- interpret or rewrite arbitrary author CSS.
function Generator.isGenerated(css)
    if type(css) ~= "string" then return false end
    local header = "/* " .. Generator.FORMAT_ID .. " v" .. Generator.FORMAT_VERSION .. " */\n"
        .. "/* Generated by Papa_KoReader Font-based CSS Generator. */"
    return css:sub(1, #header) == header
end

function Generator.read(css)
    if not Generator.isGenerated(css) then
        return nil, _("This stylesheet was not created by the Font-based CSS Generator.")
    end
    local parameters = {}
    local read_groups = { legacy_strong_em_group }
    for _, group in ipairs(Generator.groups) do
        table.insert(read_groups, group)
    end
    for _, group in ipairs(read_groups) do
        parameters[group.id] = {}
        local begin_marker = "/* BEGIN PAPA_GENERATOR_GROUP:" .. group.id .. " */"
        local end_marker = "/* END PAPA_GENERATOR_GROUP:" .. group.id .. " */"
        local first = css:find(begin_marker, 1, true)
        local first_end = css:find(end_marker, 1, true)
        if first then
            local last = css:find(end_marker, first + #begin_marker, true)
            if not last or first_end ~= last then
                return nil, _("The generated stylesheet contains an incomplete selector group.")
            end
            if css:find(begin_marker, last + #end_marker, true)
                or css:find(end_marker, last + #end_marker, true) then
                return nil, _("The generated stylesheet contains a duplicate selector group.")
            end
            local body = css:sub(first + #begin_marker, last - 1)
            local selectors = body:match("^%s*(.-)%s*{")
            if selectors ~= table.concat(group.selectors, ",\n") then
                return nil, _("The generated stylesheet selector group was modified.")
            end
            local declarations = body:match("{(.-)}")
            if not declarations then
                return nil, _("The generated selector group has no CSS rule block.")
            end
            for declaration in declarations:gmatch("[^;]+") do
                local property, value = declaration:match("^%s*([%w%-]+)%s*:%s*(.-)%s*$")
                if not property then
                    if declaration:match("%S") then
                        return nil, _("The generated stylesheet contains an invalid declaration.")
                    end
                else
                    local allowed_property = false
                    for _, allowed in ipairs(group.properties) do
                        if property == allowed then
                            allowed_property = true
                            break
                        end
                    end
                    if not allowed_property then
                        return nil, _("The generated stylesheet contains an unsupported declaration.")
                    end
                    -- The font picker needs a plain family name, but all
                    -- other editor values must retain their exact override flag.
                    if property == "font-family" then
                        value = value:gsub("%s*!important%s*$", "")
                        value = unquoteFamily(value)
                    end
                    parameters[group.id][property] = value
                end
            end
        elseif first_end then
            return nil, _("The generated stylesheet contains an orphaned selector-group marker.")
        end
    end
    -- Refuse to rewrite a stylesheet with hand-added declarations or comments.
    local rebuilt, err = Generator.build(parameters)
    if not rebuilt then return nil, err end
    local original = css:gsub("%s+$", "")
    local expected = rebuilt:gsub("%s+$", "")
    if original ~= expected then
        return nil, _("This generated stylesheet was modified outside the supported parameters. It was left untouched.")
    end
    return parameters
end

return Generator
