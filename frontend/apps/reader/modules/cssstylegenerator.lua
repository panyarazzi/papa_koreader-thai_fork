-- Font-based CSS generator for user Style Tweaks.
-- This module serializes a parameter model into a predictable stylesheet.
-- Its limited reader extracts known selector/property pairs from existing CSS.
-- Edit mode patches only changed declarations in their original rules.

local _ = require("gettext")

local Generator = {}

Generator.FORMAT_ID = "papa-koreader-font-style"
Generator.FORMAT_VERSION = 4

-- Compatibility template applied to every generated stylesheet and every
-- edited legacy stylesheet. EPUBs use many different names for centered
-- image wrappers and chapter separators, so cover common structural,
-- class-based and legacy HTML alignment patterns in one final override.
Generator.CENTERING_OVERRIDE_BEGIN = "/* PAPA_KOREADER_CENTERING_OVERRIDE_BEGIN */"
Generator.CENTERING_OVERRIDE_END = "/* PAPA_KOREADER_CENTERING_OVERRIDE_END */"
Generator.TEXT_SCOPE_OVERRIDE_BEGIN = "/* PAPA_KOREADER_TEXT_SCOPE_OVERRIDE_BEGIN */"
Generator.TEXT_SCOPE_OVERRIDE_END = "/* PAPA_KOREADER_TEXT_SCOPE_OVERRIDE_END */"
Generator.EDITOR_OVERRIDE_BEGIN = "/* PAPA_KOREADER_EDITOR_OVERRIDE_BEGIN */"
Generator.EDITOR_OVERRIDE_END = "/* PAPA_KOREADER_EDITOR_OVERRIDE_END */"

-- Keep nested text inside styled paragraphs and quote containers in the
-- typography scope of their parent. Preserve semantic bold/italic emphasis.
Generator.textScopeOverride = table.concat({
    Generator.TEXT_SCOPE_OVERRIDE_BEGIN,
    "blockquote *:not(#papa-koreader-text-scope-never-match),",
    ".blockquote *:not(#papa-koreader-text-scope-never-match),",
    ".quote *:not(#papa-koreader-text-scope-never-match),",
    '[class~="blockquote"] *:not(#papa-koreader-text-scope-never-match),',
    '[class~="quote"] *:not(#papa-koreader-text-scope-never-match),',
    "span.bracket-text *:not(#papa-koreader-text-scope-never-match),",
    "p.strong *, p.em * {",
    "    font-family: inherit !important;",
    "    font-size: inherit !important;",
    "    font-weight: inherit !important;",
    "    line-height: inherit !important;",
    "    color: inherit !important;",
    "}",
    "",
    -- A bracket span nested in p.em/p.strong must follow the paragraph's
    -- typography, not the shared Quotes/Bracketing font-size setting.
    "p.strong span.bracket-text, p.em span.bracket-text,",
    "p.strong span.bracket-text *, p.em span.bracket-text * {",
    "    font-family: inherit !important;",
    "    font-size: inherit !important;",
    "    line-height: inherit !important;",
    "    color: inherit !important;",
    "}",
    "",
    -- Bracketing inside p.em must inherit the paragraph's italic state.
    -- Keep this scoped to p.em so p.strong remains unaffected.
    "blockquote em, blockquote i,",
    ".blockquote em, .blockquote i,",
    ".quote em, .quote i,",
    '[class~="blockquote"] em, [class~="blockquote"] i,',
    '[class~="quote"] em, [class~="quote"] i,',
    "span.bracket-text em, span.bracket-text i,",
    "p.strong em, p.strong i, p.em em, p.em i {",
    -- Keep the paragraph's selected weight while preserving EPUB italic semantics.
    "    font-weight: inherit !important;",
    "    background-color: transparent !important;",
    "}",
    "",
    "blockquote strong, blockquote b,",
    ".blockquote strong, .blockquote b,",
    ".quote strong, .quote b,",
    '[class~="blockquote"] strong, [class~="blockquote"] b,',
    '[class~="quote"] strong, [class~="quote"] b,',
    "span.bracket-text strong, span.bracket-text b,",
    "p.strong strong, p.strong b, p.em strong, p.em b {",
    "    font-weight: bold !important;",
    "    background-color: transparent !important;",
    "}",
    "",
    "/* Remove the trailing paragraph gap inside the quote background. */",
    "blockquote p:last-child, .blockquote p:last-child, .quote p:last-child,",
    '[class~="blockquote"] p:last-child, [class~="quote"] p:last-child {',
    "    margin-bottom: 0 !important;",
    "}",
    Generator.TEXT_SCOPE_OVERRIDE_END,
}, "\n")

Generator.IMAGE_SETTINGS_OVERRIDE_BEGIN = "/* PAPA_KOREADER_IMAGE_SETTINGS_OVERRIDE_BEGIN */"
Generator.IMAGE_SETTINGS_OVERRIDE_END = "/* PAPA_KOREADER_IMAGE_SETTINGS_OVERRIDE_END */"

Generator.centeringOverride = table.concat({
    Generator.CENTERING_OVERRIDE_BEGIN,
    "/* Center common EPUB image, banner, separator and text containers. */",
    ".img-container, .img_container, .image-container, .image_container,",
    ".image, .illustration, .figure, figure, .cover, .banner,",
    ".chapter-banner, .chapter_banner, .chapter-image, .chapter_image,",
    ".separator, .divider, .chapter-separator, .chapter_separator,",
    ".scene-break, .scene_break,",
    ".center, p.center, div.center, center, div.flex-center,",
    ".p_img, .img-container,",
    'p[align="center"], div[align="center"], td[align="center"],',
    'p[style*="text-align: center"], div[style*="text-align: center"],',
    'p[style*="text-align:center"], div[style*="text-align:center"] {',
    "    display: block !important;",
    "    width: 100% !important;",
    "    text-align: center !important;",
    "    text-align-last: center !important;",
    "    text-indent: 0 !important;",
    "}",
    "",
    "/* Keep the Normal template's compact chapter center line centered. */",
    ".center-line {",
    "    display: block !important;",
    "    box-sizing: border-box !important;",
    "    width: 40px !important;",
    "    margin: 2em auto !important;",
    "    text-align: center !important;",
    "    text-indent: 0 !important;",
    "}",
    "",
    "/* Preserve EPUB emphasis semantics; do not force font-style in this compatibility block. */",
    "",
    "/* Global horizontal centering for every content image. KOReader retains vertical image handling. */",
    "img, svg, image {",
    "    display: block !important;",
    "    max-width: 85% !important;",
    "    margin-left: auto !important;",
    "    margin-right: auto !important;",
    "    float: none !important;",
    "}",
    "",
    "/* Keep inline separator glyphs centered inside their wrapper. */",
    ".center strong, p.center strong, div.center strong {",
    "    display: inline-block !important;",
    "    text-align: center !important;",
    "    text-indent: 0 !important;",
    "}",
    Generator.CENTERING_OVERRIDE_END,
}, "\n")

-- Serialize the editor's image values after the compatibility defaults. This
-- single marked block gives explicit Images/Centered Images settings the final
-- cascade position and is replaced, never accumulated, on every save.
local function buildImageSettingsOverride(parameters)
    local lines = { Generator.IMAGE_SETTINGS_OVERRIDE_BEGIN }
    for _, group_id in ipairs({ "images", "centered", "flex_center", "center_line", "image_containers", "centered_images" }) do
        local group = Generator.getGroup(group_id)
        local values = parameters and parameters[group_id] or {}
        local declarations = {}
        for _, property in ipairs(group.properties) do
            local value = values[property]
            if value ~= nil and value ~= "" then
                local formatted = value
                if not formatted:match("!important%s*$") then
                    formatted = formatted .. " !important"
                end
                declarations[#declarations + 1] = "    " .. property .. ": " .. formatted .. ";"
            end
        end
        if #declarations > 0 then
            lines[#lines + 1] = table.concat(group.selectors, ",\n") .. " {"
            for _, declaration in ipairs(declarations) do
                lines[#lines + 1] = declaration
            end
            lines[#lines + 1] = "}"
        end
    end
    lines[#lines + 1] = Generator.IMAGE_SETTINGS_OVERRIDE_END
    return table.concat(lines, "\n")
end

-- Remove every complete block owned by this generator. Older saves may
-- already contain repeated copies; normalize those copies without touching
-- user-authored CSS outside the explicit marker boundaries.
local function stripMarkedBlocks(css, begin_marker, end_marker, error_message)
    while true do
        local first = css:find(begin_marker, 1, true)
        local last = css:find(end_marker, 1, true)
        if not first and not last then
            return css
        end
        if not first or not last or last < first then
            return nil, error_message
        end
        local after = last + #end_marker
        css = css:sub(1, first - 1) .. css:sub(after)
    end
end

local function stripEditorOverride(css)
    return stripMarkedBlocks(
        css,
        Generator.EDITOR_OVERRIDE_BEGIN,
        Generator.EDITOR_OVERRIDE_END,
        _("The stylesheet contains an incomplete CSS Editor override block.")
    )
end

local function stripCenteringOverride(css)
    return stripMarkedBlocks(
        css,
        Generator.CENTERING_OVERRIDE_BEGIN,
        Generator.CENTERING_OVERRIDE_END,
        _("The stylesheet contains an incomplete centering compatibility block.")
    )
end

local function stripImageSettingsOverride(css)
    return stripMarkedBlocks(
        css,
        Generator.IMAGE_SETTINGS_OVERRIDE_BEGIN,
        Generator.IMAGE_SETTINGS_OVERRIDE_END,
        _("The stylesheet contains an incomplete image settings block.")
    )
end


-- Paragraph margins collapse with the adjacent blockquote margin in CSS.
-- Render Paragraphs > Space Before as non-collapsing top padding only at this
-- boundary, while keeping the ordinary paragraph margin for other contexts.
Generator.PARAGRAPH_QUOTE_SPACING_BEGIN = "/* PAPA_KO_READER_PARAGRAPH_AFTER_BLOCKQUOTE_BEGIN */"
Generator.PARAGRAPH_QUOTE_SPACING_END = "/* PAPA_KO_READER_PARAGRAPH_AFTER_BLOCKQUOTE_END */"

-- Keep the editor-selected Block Quotes background above EPUB and legacy
-- declarations. Patching an earlier blockquote rule in place may lose to a
-- later !important declaration in the book stylesheet.
Generator.BLOCKQUOTE_BACKGROUND_OVERRIDE_BEGIN = "/* PAPA_KO_READER_BLOCKQUOTE_BACKGROUND_OVERRIDE_BEGIN */"
Generator.BLOCKQUOTE_BACKGROUND_OVERRIDE_END = "/* PAPA_KO_READER_BLOCKQUOTE_BACKGROUND_OVERRIDE_END */"
Generator.BLOCKQUOTE_LAYOUT_OVERRIDE_BEGIN = "/* PAPA_KO_READER_BLOCKQUOTE_LAYOUT_OVERRIDE_BEGIN */"
Generator.BLOCKQUOTE_LAYOUT_OVERRIDE_END = "/* PAPA_KO_READER_BLOCKQUOTE_LAYOUT_OVERRIDE_END */"

local function appendBlockquoteBackgroundOverride(css, value)
    local clean, strip_err = stripMarkedBlocks(
        css,
        Generator.BLOCKQUOTE_BACKGROUND_OVERRIDE_BEGIN,
        Generator.BLOCKQUOTE_BACKGROUND_OVERRIDE_END,
        _("The stylesheet contains an incomplete Block Quotes background block.")
    )
    if not clean then return nil, strip_err end
    if value == nil or value == "" then
        return clean
    end
    local valid, validation_error = Generator.validateProperty("background-color", value)
    if not valid then return nil, validation_error end
    local formatted = value
    if not formatted:match("!important%s*$") then
        formatted = formatted .. " !important"
    end
    clean = clean:gsub("%s+$", "")
    if clean ~= "" then clean = clean .. "\n\n" end
    return clean .. table.concat({
        Generator.BLOCKQUOTE_BACKGROUND_OVERRIDE_BEGIN,
        "blockquote, .blockquote, .quote, [class~=\"blockquote\"], [class~=\"quote\"] {",
        "    display: block !important;",
        "    background: " .. formatted .. ";",
        "    background-color: " .. formatted .. ";",
        "}",
        "",
        -- Keep the background on the quote container only. Painting both
        -- the container and every paragraph creates overlapping bands:
        -- paragraph line boxes, indentation and short final lines can appear
        -- as a second shade on e-ink renderers.
        "blockquote p, .blockquote p, .quote p,",
        '[class~="blockquote"] p, [class~="quote"] p {',
        "    background: transparent !important;",
        "    background-color: transparent !important;",
        "}",
        Generator.BLOCKQUOTE_BACKGROUND_OVERRIDE_END,
    }, "\n") .. "\n"
end

local function finalizeQuoteBackground(css, explicit_value, explicitly_cleared, parsed_parameters)
    local value = explicit_value
    if not explicitly_cleared and value == nil then
        local parsed = parsed_parameters or Generator.parse(css)
        value = parsed.blockquote_appearance and parsed.blockquote_appearance["background-color"]
    end
    return appendBlockquoteBackgroundOverride(css, value)
end


-- Canonical Block Quotes layout from the two user-verified clean CSS
-- templates. Replace this editor-owned block as a unit on every save,
-- leaving EPUB-authored CSS outside the marker untouched.
local function appendBlockquoteLayoutOverride(css, parsed_parameters)
    local clean, strip_err = stripMarkedBlocks(
        css,
        Generator.BLOCKQUOTE_LAYOUT_OVERRIDE_BEGIN,
        Generator.BLOCKQUOTE_LAYOUT_OVERRIDE_END,
        _("The stylesheet contains an incomplete Block Quotes layout block.")
    )
    if not clean then return nil, strip_err end

    local parsed = parsed_parameters or Generator.parse(clean)
    local appearance = parsed.blockquote_appearance or {}
    local spacing = parsed.blockquote_spacing or {}
    local legacy = parsed.blockquote or {}

    local function value(property, candidate, fallback)
        if type(candidate) == "string" and candidate ~= "" then
            local valid = Generator.validateProperty(property, candidate)
            if valid then return candidate end
        end
        return fallback
    end

    local display = value("display", appearance["display"], "block")
    local width = value("width", appearance["width"], "auto")
    local indent = value("text-indent", appearance["text-indent"], "1.8em")
    local alignment = value("text-align", appearance["text-align"], "justify")
    local alignment_last = value("text-align-last", appearance["text-align-last"], "left")
    local margin_top = value("margin-top", spacing["margin-top"], "0.2em")
    local margin_bottom = value("margin-bottom", spacing["margin-bottom"], "0.1em")
    local margin_left = value("margin-left", spacing["margin-left"], "0")
    local margin_right = value("margin-right", spacing["margin-right"], "0")
    local padding = value("padding", appearance["padding"], "0")
    local box_sizing = value("box-sizing", appearance["box-sizing"], "border-box")
    local max_width = value("max-width", appearance["max-width"], "100%")
    local background = appearance["background-color"] or legacy["background-color"] or "transparent"
    if not Generator.validateProperty("background-color", background) then
        background = "transparent"
    end

    clean = clean:gsub("%s+$", "")
    if clean ~= "" then clean = clean .. "\n\n" end
    return clean .. table.concat({
        Generator.BLOCKQUOTE_LAYOUT_OVERRIDE_BEGIN,
        "/* Block Quotes: stable block layout and first-line indentation. */",
        'blockquote, .blockquote, .quote, [class~="blockquote"], [class~="quote"] {',
        "    display: " .. display .. " !important;",
        "    width: " .. width .. " !important;",
        "    min-width: 0 !important;",
        "    max-width: " .. max_width .. " !important;",
        "    box-sizing: " .. box_sizing .. " !important;",
        "    float: none !important;",
        "    clear: both !important;",
        "    margin-top: " .. margin_top .. " !important;",
        "    margin-bottom: " .. margin_bottom .. " !important;",
        "    margin-left: " .. margin_left .. " !important;",
        "    margin-right: " .. margin_right .. " !important;",
        "    padding: " .. padding .. " !important;",
        "    background: " .. background .. " !important;",
        "    text-indent: " .. indent .. " !important;",
        "    text-align: " .. alignment .. " !important;",
        "    text-align-last: " .. alignment_last .. " !important;",
        "}",
        "",
        "/* Keep quote paragraphs aligned with the quote container. */",
        "blockquote p:not(.strong):not(.em):not(.center),",
        ".blockquote p:not(.strong):not(.em):not(.center),",
        ".quote p:not(.strong):not(.em):not(.center),",
        '[class~="blockquote"] p:not(.strong):not(.em):not(.center),',
        '[class~="quote"] p:not(.strong):not(.em):not(.center),',
        "blockquote div:not(.center), .blockquote div:not(.center),",
        '.quote div:not(.center), [class~="blockquote"] div:not(.center),',
        '[class~="quote"] div:not(.center) {',
        "    text-indent: " .. indent .. " !important;",
        "    text-align: " .. alignment .. " !important;",
        "    text-align-last: " .. alignment_last .. " !important;",
        "    padding: 0 !important;",
        "    background: transparent !important;",
        "    background-color: transparent !important;",
        "    font-family: inherit !important;",
        "    font-weight: inherit !important;",
        "    font-size: inherit !important;",
        "    line-height: inherit !important;",
        "    color: inherit !important;",
        "}",
        "",
        "blockquote p:last-child, .blockquote p:last-child, .quote p:last-child,",
        '[class~="blockquote"] p:last-child, [class~="quote"] p:last-child {',
        "    margin-bottom: 0 !important;",
        "}",
        Generator.BLOCKQUOTE_LAYOUT_OVERRIDE_END,
    }, "\n") .. "\n"
end

local function appendParagraphAfterBlockquoteSpacing(css, value)
    local clean, strip_err = stripMarkedBlocks(
        css,
        Generator.PARAGRAPH_QUOTE_SPACING_BEGIN,
        Generator.PARAGRAPH_QUOTE_SPACING_END,
        _("The stylesheet contains an incomplete paragraph/blockquote spacing block.")
    )
    if not clean then return nil, strip_err end
    css = clean
    if value == nil or value == "" then
        return css
    end
    local valid, validation_error = Generator.validateProperty("margin-top", value)
    if not valid then return nil, validation_error end
    local formatted = value
    if not formatted:match("!important%s*$") then formatted = formatted .. " !important" end
    css = css:gsub("%s+$", "")
    return css .. "\n\n" .. table.concat({
        Generator.PARAGRAPH_QUOTE_SPACING_BEGIN,
        "/* Avoid margin collapsing: Paragraphs > Space Before is represented by padding here. */",
        "blockquote + p:not(.strong):not(.em),",
        ".blockquote + p:not(.strong):not(.em), .quote + p:not(.strong):not(.em),",
        '[class~="blockquote"] + p:not(.strong):not(.em), [class~="quote"] + p:not(.strong):not(.em),',
        "blockquote + .body-text, blockquote + .p-body-text,",
        ".blockquote + .body-text, .blockquote + .p-body-text,",
        ".quote + .body-text, .quote + .p-body-text,",
        '[class~="blockquote"] + .body-text, [class~="blockquote"] + .p-body-text,',
        '[class~="quote"] + .body-text, [class~="quote"] + .p-body-text {',
        "    margin-top: 0 !important;",
        "    padding-top: " .. formatted .. ";",
        "}",
        Generator.PARAGRAPH_QUOTE_SPACING_END,
    }, "\n") .. "\n"
end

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
        id = "topic_headings",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Topic Headings"),
        selectors = { "h1.topic", "h1.sub-topic", "h2.topic", "h2.sub-topic", "h2.sub-topic .title" },
        properties = {
            "display", "box-sizing", "width", "font-family", "font-weight", "font-size",
            "line-height", "letter-spacing", "text-align", "text-indent",
            "margin-top", "margin-bottom", "padding", "background-color", "border-left", "border-right",
        },
    },
    {
        id = "first_paragraph",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("First Paragraph"),
        selectors = { "body p:first-of-type:not(.strong):not(.em)" },
        parse_selectors = { "body p:first-of-type" },
        properties = { "text-indent" },
    },
    {
        id = "quote_paragraphs",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Quote Paragraphs"),
        selectors = { "blockquote p", ".blockquote p", ".quote p", '[class~="blockquote"] p', '[class~="quote"] p' },
        properties = { "font-style", "text-indent", "margin-top", "margin-bottom" },
    },
    {
        id = "bold_class",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Bold Class"),
        selectors = { ".bold" },
        properties = { "font-family", "font-weight", "font-style" },
    },
    {
        id = "small_text",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Small Text"),
        selectors = { ".small", "small" },
        properties = { "font-weight", "font-style", "font-size" },
    },
    {
        id = "center_line",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Center Line"),
        selectors = { ".center-line" },
        properties = { "display", "box-sizing", "font-family", "width", "margin", "text-align", "color" },
    },
    {
        id = "image_containers",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Image Containers"),
        selectors = { ".p_img", ".img-container" },
        properties = { "text-align", "text-indent", "margin-top", "margin-bottom", "width" },
    },
    {
        id = "chapter_banner",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Chapter Banner Image"),
        selectors = { ".chapter-img" },
        properties = { "width", "max-height" },
    },
    {
        id = "ending_images",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Ending Images"),
        selectors = { ".endvol-img", ".endbook-img" },
        properties = { "max-width", "height" },
    },
    {
        id = "volume_cover",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Volume Cover Image"),
        selectors = { ".volimg" },
        properties = { "max-width", "max-height", "margin", "object-fit" },
    },
    {
        id = "sequence_blocks",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Sequence Blocks"),
        selectors = { "div.sequence" },
        properties = { "display", "text-indent", "margin" },
    },
    {
        id = "footnote_reference",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Footnote Reference"),
        selectors = { ".footnote-ref" },
        properties = { "font-weight", "font-size", "vertical-align", "text-decoration", "padding-left" },
    },
    {
        id = "footnotes_container",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Footnotes Container"),
        selectors = { ".footnotes", 'section[epub|type~="footnotes"]' },
        properties = { "font-size", "margin-top", "border-top", "padding-top" },
    },
    {
        id = "footnotes_heading",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Footnotes Heading"),
        selectors = { ".footnotes h2", 'section[epub|type~="footnotes"] h2' },
        properties = { "font-family", "font-weight", "text-align", "text-indent" },
    },
    {
        id = "footnotes_list",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Footnotes List"),
        selectors = { ".footnotes ol", 'section[epub|type~="footnotes"] ol' },
        properties = { "padding-left" },
    },
    {
        id = "footnotes_item",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Individual Footnote"),
        selectors = { ".footnotes li", 'section[epub|type~="footnotes"] li' },
        properties = { "margin-bottom" },
    },
    {
        id = "back_link",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Back Link"),
        selectors = { ".back-link" },
        properties = { "text-decoration", "white-space" },
    },
    {
        id = "strong_em_paragraphs",
        title = _("Bold / Italic Paragraphs"),
        selectors = { "p.strong", "p.em" },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "margin-top", "margin-bottom", "padding-left", "padding-right", "text-align" },
    },
    {
        id = "inline_bold",
        title = _("Bold Text"),
        selectors = { "strong", "b" },
        properties = { "font-family", "font-weight", "font-size", "line-height" },
    },
    {
        id = "inline_italic",
        title = _("Italic Text"),
        selectors = { "em", "i" },
        properties = { "font-family", "font-weight", "font-size", "line-height" },
    },
    {
        id = "nested_emphasis",
        title = _("Nested emphasis in paragraphs"),
        hidden = true, -- internal compatibility rule; users should not need to configure it
        selectors = {
            "p.em strong", "p.em em", "p.strong strong", "p.strong em",
            "blockquote p.em strong", "blockquote p.em em",
            "blockquote p.strong strong", "blockquote p.strong em",
        },
        properties = { "font-size" },
    },
    {
        id = "blockquote",
        title = _("Blockquotes"),
        hidden = true, -- legacy parser/build group; replaced in the editor by Quotes
        selectors = { "blockquote", ".blockquote", ".quote", '[class~="blockquote"]', '[class~="quote"]' },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "text-align", "text-align-last", "background-color", "padding", "margin", "box-sizing" },
    },
    {
        id = "blockquote_paragraph",
        title = _("Blockquote Paragraphs"),
        hidden = true, -- legacy parser/build group; replaced in the editor by Quotes
        selectors = { "blockquote p:not(.strong):not(.em):not(.center)", "blockquote span:not(.bracket-text)", "blockquote div:not(.center)", ".blockquote p:not(.strong):not(.em):not(.center)", ".quote p:not(.strong):not(.em):not(.center)", '[class~="blockquote"] p:not(.strong):not(.em):not(.center)', '[class~="quote"] p:not(.strong):not(.em):not(.center)' },
        parse_selectors = { "blockquote p", ".blockquote p", ".quote p", '[class~="blockquote"] p', '[class~="quote"] p' },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "margin-top", "margin-bottom" },
    },
    {
        id = "blockquote_strong_paragraph",
        title = _("Bold Paragraphs in Blockquotes"),
        hidden = true, -- legacy parser/build group; replaced in the editor by Quotes
        selectors = { "blockquote p.strong", ".blockquote p.strong", ".quote p.strong", '[class~="blockquote"] p.strong', '[class~="quote"] p.strong' },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "margin-top", "margin-bottom" },
    },
    {
        id = "blockquote_em_paragraph",
        title = _("Italic Paragraphs in Blockquotes"),
        hidden = true, -- legacy parser/build group; replaced in the editor by Quotes
        selectors = { "blockquote p.em", ".blockquote p.em", ".quote p.em", '[class~="blockquote"] p.em', '[class~="quote"] p.em' },
        properties = { "font-family", "font-weight", "font-size", "line-height", "text-indent", "margin-top", "margin-bottom" },
    },
    {
        id = "blockquote_inline_strong",
        title = _("Bold Text in Blockquotes"),
        hidden = true, -- legacy parser/build group; replaced in the editor by Quotes
        selectors = { "blockquote strong", ".blockquote strong", ".quote strong", '[class~="blockquote"] strong', '[class~="quote"] strong' },
        properties = { "font-family", "font-weight" },
    },
    {
        id = "blockquote_inline_em",
        title = _("Italic Text in Blockquotes"),
        hidden = true, -- legacy parser/build group; replaced in the editor by Quotes
        selectors = { "blockquote em", ".blockquote em", ".quote em", '[class~="blockquote"] em', '[class~="quote"] em' },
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
        id = "flex_center",
        optional = true,
        hidden = true, -- retained for legacy stylesheet parsing; not part of the unified editor menu
        title = _("Flex Center Divider"),
        selectors = { "div.flex-center" },
        properties = { "display", "width", "text-align", "text-indent", "margin-left", "margin-right" },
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
        properties = { "display", "text-align", "text-align-last", "margin", "margin-top", "margin-bottom", "max-width", "border-top", "border-bottom" },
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
        hidden = true, -- legacy parser/build group; replaced in the editor by Quotes
        selectors = { "span.bracket-text" },
        properties = { "font-family", "font-weight", "font-size", "background-color", "display", "box-shadow" },
    },
    {
        id = "quotes",
        title = _("Quotes"),
        selectors = { "blockquote", "span.bracket-text", ".blockquote", ".quote", '[class~="blockquote"]', '[class~="quote"]' },
        properties = { "font-family", "font-weight", "font-size", "line-height", "color" },
    },
    {
        id = "blockquote_appearance",
        title = _("Block Quotes — Appearance"),
        hidden = true, -- shown inside the unified Quotes editor
        selectors = { "blockquote", ".blockquote", ".quote", '[class~="blockquote"]', '[class~="quote"]' },
        properties = {
            "display", "width", "max-width",
            "text-indent", "text-align", "text-align-last",
            "background-color", "padding", "box-sizing",
            "box-shadow", "border", "border-radius",
            "border-width", "border-style", "border-color",
        },
    },
    {
        id = "blockquote_spacing",
        title = _("Block Quotes — Spacing"),
        hidden = true, -- shown as a subsection inside the unified Quotes editor
        selectors = { "blockquote", ".blockquote", ".quote", '[class~="blockquote"]', '[class~="quote"]' },
        properties = { "margin-top", "margin-bottom", "margin-left", "margin-right" },
    },
}

local function hasTextScopeParameters(parameters)
    local group_ids = { "strong_em_paragraphs", "inline_bold", "inline_italic", "quotes" }
    for _, group_id in ipairs(group_ids) do
        local group = Generator.getGroup(group_id)
        local values = parameters and parameters[group_id]
        if group and values then
            for _, property in ipairs(group.properties) do
                local value = values[property]
                if value ~= nil and value ~= "" then return true end
            end
        end
    end
    return false
end

local function hasQuoteChanges(changes)
    local quote_group_ids = {
        "quotes", "blockquote", "blockquote_appearance", "blockquote_paragraph",
        "blockquote_strong_paragraph", "blockquote_em_paragraph",
        "blockquote_inline_strong", "blockquote_inline_em", "bracket_text",
        "blockquote_spacing",
    }
    for _, group_id in ipairs(quote_group_ids) do
        if changes and changes[group_id] then return true end
    end
    return false
end

local function validValue(value)
    return type(value) == "string"
        and value ~= ""
        and not value:find("[;{}]")
        and not value:find("[%z\1-\31\127]")
        and not value:find("/*", 1, true)
        and not value:find("*/", 1, true)
end

local function isCssFunctionValue(value)
    return value:match("^calc%s*%(.+%)$") ~= nil
        or value:match("^min%s*%(.+%)$") ~= nil
        or value:match("^max%s*%(.+%)$") ~= nil
        or value:match("^clamp%s*%(.+%)$") ~= nil
        or value:match("^var%s*%(.+%)$") ~= nil
        or value:match("^env%s*%(.+%)$") ~= nil
end

local function isCssVariableValue(value)
    return value:match("^var%s*%(.+%)$") ~= nil
end

local function isLength(value)
    return value == "0"
        or value:match("^[%+%-]?%d*%.?%d+([%%a-zA-Z]+)$") ~= nil
        or isCssFunctionValue(value)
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
            or (weight and weight >= 1 and weight <= 1000) or isCssVariableValue(value) then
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
        or property == "padding-left" or property == "padding-right"
        or property == "max-width" or property == "height"
        or property == "margin-left" or property == "margin-right" then
        if (property == "margin-top" or property == "margin-bottom" or property == "margin-left"
            or property == "margin-right" or property == "height") and lower == "auto" then
            return true
        end
        if isLength(value) then return true end
    elseif property == "margin" or property == "padding" then
        if lower == "auto" or isCssFunctionValue(value) then return true end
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
            or lower == "justify" or lower == "start" or lower == "end"
            or isCssVariableValue(value) then
            return true
        end
    elseif property == "word-break" then
        if lower == "normal" or lower == "break-all" or lower == "keep-all" or lower == "break-word"
            or isCssVariableValue(value) then
            return true
        end
    elseif property == "hyphens" then
        if lower == "none" or lower == "manual" or lower == "auto" or isCssVariableValue(value) then return true end
    elseif property == "display" then
        if lower == "block" or lower == "inline" or lower == "inline-block"
            or lower == "none" or lower == "flex" or lower == "grid"
            or isCssVariableValue(value) then
            return true
        end
    elseif property == "box-sizing" then
        if lower == "content-box" or lower == "border-box" or isCssVariableValue(value) then return true end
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
    local lower_value = value:lower()
    if lower_value == "inherit" or lower_value == "initial" or lower_value == "unset"
        or lower_value == "revert" or lower_value == "revert-layer" then
        return value
    end
    local result = {}
    for _, part in ipairs(splitFamilyList(value)) do
        part = part:match("^%s*(.-)%s*$")
        if part:match("^(['\"]).*%1$") or generic_families[part:lower()]
            or part:match("^[%a%-]+%s*%(.+%)$") then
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

local function cssSplitSelectors(selectors)
    local result, current = {}, {}
    local quote, escaped = nil, false
    local parens, brackets = 0, 0
    for i = 1, #selectors do
        local char = selectors:sub(i, i)
        if quote then
            current[#current + 1] = char
            if escaped then
                escaped = false
            elseif char == "\\" then
                escaped = true
            elseif char == quote then
                quote = nil
            end
        elseif char == "'" or char == '"' then
            quote = char
            current[#current + 1] = char
        elseif char == "(" then
            parens = parens + 1
            current[#current + 1] = char
        elseif char == ")" then
            parens = math.max(0, parens - 1)
            current[#current + 1] = char
        elseif char == "[" then
            brackets = brackets + 1
            current[#current + 1] = char
        elseif char == "]" then
            brackets = math.max(0, brackets - 1)
            current[#current + 1] = char
        elseif char == "," and parens == 0 and brackets == 0 then
            local item = table.concat(current):match("^%s*(.-)%s*$")
            if item ~= "" then result[#result + 1] = item end
            current = {}
        else
            current[#current + 1] = char
        end
    end
    local item = table.concat(current):match("^%s*(.-)%s*$")
    if item ~= "" then result[#result + 1] = item end
    return result
end

-- Collect ordinary style rules at any nesting depth. At-rules such as
-- @media and @supports contain nested rules, so a first-closing-brace scan
-- would mistake the wrapper for a style rule and lose its declarations.
local function cssCollectParseRules(css, first, last, rules)
    local i, segment_start = first, first
    local quote, escaped = nil, false
    while i <= last do
        local char = css:sub(i, i)
        local next_two = css:sub(i, i + 1)
        if quote then
            if escaped then
                escaped = false
            elseif char == "\\" then
                escaped = true
            elseif char == quote then
                quote = nil
            end
            i = i + 1
        elseif next_two == "/*" then
            local comment_end = css:find("*/", i + 2, true)
            if not comment_end then return nil end
            i = comment_end + 2
        elseif char == "'" or char == '"' then
            quote = char
            i = i + 1
        elseif char == "{" then
            local depth, inner_quote, inner_escaped = 1, nil, false
            local j = i + 1
            while j <= last and depth > 0 do
                local inner = css:sub(j, j)
                local pair = css:sub(j, j + 1)
                if inner_quote then
                    if inner_escaped then inner_escaped = false
                    elseif inner == "\\" then inner_escaped = true
                    elseif inner == inner_quote then inner_quote = nil end
                elseif pair == "/*" then
                    local comment_end = css:find("*/", j + 2, true)
                    if not comment_end then return nil end
                    j = comment_end + 2
                elseif inner == "'" or inner == '"' then
                    inner_quote = inner
                elseif inner == "{" then depth = depth + 1
                elseif inner == "}" then depth = depth - 1 end
                j = j + 1
            end
            if depth ~= 0 then return nil end
            local close_pos = j - 1
            local prelude = css:sub(segment_start, i - 1)
            local selectors = prelude:match("^%s*(.-)%s*$") or ""
            if selectors ~= "" then
                if selectors:match("^@") then
                    if not cssCollectParseRules(css, i + 1, close_pos - 1, rules) then return nil end
                else
                    rules[#rules + 1] = {
                        selectors = selectors,
                        body = css:sub(i + 1, close_pos - 1),
                    }
                end
            end
            i = close_pos + 1
            segment_start = i
        elseif char == ";" then
            segment_start = i + 1
            i = i + 1
        elseif char == "}" then
            return true
        else
            i = i + 1
        end
    end
    return true
end

-- Expand a CSS margin shorthand into its four sides for the independent
-- Block Quotes and Bracketing spacing controls.
local function expandMarginShorthand(value)
    local parts = {}
    for part in value:gmatch("%S+") do
        parts[#parts + 1] = part
    end
    if #parts < 1 or #parts > 4 then return nil end
    local top, right, bottom, left
    if #parts == 1 then
        top, right, bottom, left = parts[1], parts[1], parts[1], parts[1]
    elseif #parts == 2 then
        top, bottom, right, left = parts[1], parts[1], parts[2], parts[2]
    elseif #parts == 3 then
        top, right, left, bottom = parts[1], parts[2], parts[2], parts[3]
    else
        top, right, bottom, left = parts[1], parts[2], parts[3], parts[4]
    end
    return {
        ["margin-top"] = top,
        ["margin-right"] = right,
        ["margin-bottom"] = bottom,
        ["margin-left"] = left,
    }
end

-- Read the last declaration found for each supported selector/property.
-- The source CSS is retained separately; Edit mode uses applyChanges() to patch it.
local function readImageSettingsOverride(css)
    local first = css:find(Generator.IMAGE_SETTINGS_OVERRIDE_BEGIN, 1, true)
    local last = css:find(Generator.IMAGE_SETTINGS_OVERRIDE_END, 1, true)
    if not first and not last then return nil end
    if not first or not last or last < first then return nil, "incomplete" end
    local block = css:sub(first, last + #Generator.IMAGE_SETTINGS_OVERRIDE_END - 1)
    local clean = block:gsub("/%*.-%*/", function(comment)
        return comment:gsub("[^\\n]", " ")
    end)
    local rules = {}
    if not cssCollectParseRules(clean, 1, #clean, rules) then
        return nil, "invalid"
    end
    local result = { images = {}, centered = {}, flex_center = {}, center_line = {}, image_containers = {}, centered_images = {} }
    for _, rule in ipairs(rules) do
        local selector_set = {}
        for _, selector in ipairs(cssSplitSelectors(rule.selectors)) do
            selector_set[selector] = true
        end
        for _, group_id in ipairs({ "images", "centered", "flex_center", "center_line", "image_containers", "centered_images" }) do
            local group = Generator.getGroup(group_id)
            local matches = false
            for _, selector in ipairs(group.selectors) do
                if selector_set[selector] then
                    matches = true
                    break
                end
            end
            if matches then
                for declaration in rule.body:gmatch("([^;]+)") do
                    local property, value = declaration:match("^%s*([%w%-]+)%s*:%s*(.-)%s*$")
                    if property then
                        property = property:lower()
                        value = value:gsub("%s*!important%s*$", "")
                        for _, allowed in ipairs(group.properties) do
                            if allowed == property and value ~= "" then
                                result[group_id][property] = value
                                break
                            end
                        end
                    end
                end
            end
        end
    end
    return result
end

local function copyImageSettings(target, source)
    target.images = target.images or {}
    target.centered_images = target.centered_images or {}
    for _, group_id in ipairs({ "images", "centered_images" }) do
        local values = source and source[group_id]
        if values then
            for property, value in pairs(values) do
                if value ~= nil and value ~= "" then
                    target[group_id][property] = value
                end
            end
        end
    end
end

local function imageSettingsForSave(original_css, parsed, changes)
    local result = { images = {}, centered_images = {} }
    local stored = readImageSettingsOverride(original_css)
    if stored then
        copyImageSettings(result, stored)
    elseif Generator.isGenerated(original_css) then
        -- Migrate values from older generator files, whose image controls were
        -- stored only in the ordinary selector groups.
        copyImageSettings(result, parsed)
    else
        -- For arbitrary publisher CSS, keep explicit sizing/display values,
        -- but let the compatibility defaults center images unless the user
        -- changes a margin in the editor.
        for _, group_id in ipairs({ "images", "centered_images" }) do
            local value = parsed[group_id] and parsed[group_id]["max-width"]
            if value and value ~= "" and result.images["max-width"] == nil then
                result.images["max-width"] = value
            end
        end
    end
    for _, group_id in ipairs({ "images", "centered_images" }) do
        for property, value in pairs(changes and changes[group_id] or {}) do
            if value == false or value == nil or value == "" then
                result[group_id][property] = nil
            else
                result[group_id][property] = value
            end
        end
    end
    return result
end

local function stripTextScopeOverride(css)
    return stripMarkedBlocks(
        css,
        Generator.TEXT_SCOPE_OVERRIDE_BEGIN,
        Generator.TEXT_SCOPE_OVERRIDE_END,
        _("The stylesheet contains an incomplete text-scope compatibility block.")
    )
end

local function hasParagraphEmphasisParameters(parameters)
    local values = parameters and parameters.strong_em_paragraphs
    if not values then return false end
    for _, value in pairs(values) do
        if value ~= nil and value ~= "" and value ~= false then return true end
    end
    return false
end

local function appendCenteringOverride(css, include_text_scope, parameters, include_paragraph_emphasis)
    local clean, err = stripCenteringOverride(css)
    if not clean then return nil, err end
    clean, err = stripTextScopeOverride(clean)
    if not clean then return nil, err end
    clean, err = stripImageSettingsOverride(clean)
    if not clean then return nil, err end
    clean = clean:gsub("%s+$", "")
    if clean ~= "" then clean = clean .. "\n\n" end
    clean = clean .. Generator.centeringOverride .. "\n\n"
    clean = clean .. buildImageSettingsOverride(parameters) .. "\n"
    -- Add inheritance protection only when an editor typography scope is set.
    -- The semantic p.em paragraph rule lives inside this replaceable block so
    -- repeated edits never accumulate compatibility CSS.
    if include_text_scope then
        local text_scope = Generator.textScopeOverride
        if include_paragraph_emphasis then
            local ending = text_scope:find(Generator.TEXT_SCOPE_OVERRIDE_END, 1, true)
            if ending then
                text_scope = text_scope:sub(1, ending - 1)
                    .. "p.strong {\n    font-style: normal !important;\n}\n"
                    .. "p.em {\n    font-style: italic !important;\n}\n"
                    .. text_scope:sub(ending)
            end
        end
        clean = clean .. "\n" .. text_scope .. "\n"
    end
    return clean
end


function Generator.parse(css)
    local parameters = {}
    for _, group in ipairs(Generator.groups) do
        parameters[group.id] = {}
    end
    if type(css) ~= "string" then return parameters end

    -- Compatibility CSS is generated output, not an editor setting. Strip it
    -- before parsing so its trailing !important declarations cannot replace
    -- the values the user selected in the Images/Centered Images groups.
    local without_centering_override = stripCenteringOverride(css)
    if not without_centering_override then return parameters end
    css = without_centering_override

    local clean = css:gsub("/%*.-%*/", function(comment)
        return comment:gsub("[^\n]", " ")
    end)
    local rules = {}
    if not cssCollectParseRules(clean, 1, #clean, rules) then
        return parameters
    end
    local quote_property_priorities = {}
    for _, rule in ipairs(rules) do
        local selector_set = {}
        local quote_priority = 0
        for _, selector in ipairs(cssSplitSelectors(rule.selectors)) do
            selector_set[selector] = true
            if selector == "blockquote" or selector == ".blockquote" or selector == ".quote"
                or selector == '[class~="blockquote"]' or selector == '[class~="quote"]' then
                quote_priority = math.max(quote_priority, 3)
            elseif selector:match("^blockquote%s+p") or selector:match("^%.blockquote%s+p")
                or selector:match("^%.quote%s+p") or selector:match("^%[class~=\"blockquote\"%]%s+p")
                or selector:match("^%[class~=\"quote\"%]%s+p")
                or selector:match("^blockquote%s+span")
                or selector:match("^blockquote%s+div") then
                quote_priority = math.max(quote_priority, 2)
            elseif selector == "span.bracket-text" then
                quote_priority = math.max(quote_priority, 1)
            end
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
        if quote_priority > 0 then matched.quotes = true end
        if next(matched) then
            for declaration in rule.body:gmatch("([^;]+)") do
                local property, value = declaration:match("^%s*([%w%-]+)%s*:%s*(.-)%s*$")
                if property and value and value ~= "" then
                    property = property:lower()
                    value = value:gsub("%s*!important%s*$", "")
                    if property == "font-family" then
                        value = unquoteFamily(value)
                    end
                    for group_id in pairs(matched) do
                        local group = Generator.getGroup(group_id)
                        local expanded_margin = property == "margin" and expandMarginShorthand(value) or nil
                        if expanded_margin and group_id == "blockquote_spacing" then
                            for side_property, side_value in pairs(expanded_margin) do
                                for _, allowed in ipairs(group.properties) do
                                    if allowed == side_property then
                                        parameters[group_id][side_property] = side_value
                                        break
                                    end
                                end
                            end
                        else
                            for _, allowed in ipairs(group.properties) do
                                if allowed == property then
                                    if group_id == "quotes" then
                                        local previous_priority = quote_property_priorities[property] or 0
                                        if quote_priority >= previous_priority then
                                            parameters[group_id][property] = value
                                            quote_property_priorities[property] = quote_priority
                                        end
                                    else
                                        parameters[group_id][property] = value
                                    end
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Older generated stylesheets stored quote typography and block styling in
    -- legacy groups. Recover those values into the unified editor model.
    local quote_values = parameters.quotes
    local fallback_groups = {
        ["font-family"] = { "blockquote_paragraph", "bracket_text" },
        ["font-weight"] = { "blockquote_paragraph", "bracket_text" },
        ["font-size"] = { "blockquote_paragraph", "bracket_text" },
        ["line-height"] = { "blockquote_paragraph", "bracket_text" },
        ["text-indent"] = { "blockquote_paragraph" },
        ["background-color"] = { "bracket_text" },
        ["display"] = { "bracket_text" },
        ["box-shadow"] = { "bracket_text" },
    }
    for property, group_ids in pairs(fallback_groups) do
        if quote_values[property] == nil then
            for _, group_id in ipairs(group_ids) do
                local value = parameters[group_id] and parameters[group_id][property]
                if value ~= nil then
                    quote_values[property] = value
                    break
                end
            end
        end
    end
    local appearance_group = parameters.blockquote_appearance
    local appearance_properties = {
        "text-indent", "text-align", "text-align-last",
        "background-color", "padding", "box-sizing", "max-width",
        "box-shadow", "border", "border-radius",
        "border-width", "border-style", "border-color",
    }
    for _, property in ipairs(appearance_properties) do
        if appearance_group[property] == nil then
            appearance_group[property] = (parameters.blockquote and parameters.blockquote[property])
                or (parameters.quotes and parameters.quotes[property])
        end
    end
    local image_settings, image_settings_error = readImageSettingsOverride(css)
    if image_settings_error then
        return parameters
    elseif image_settings then
        -- Once the editor-owned image settings block exists, its values are
        -- authoritative. Unset properties deliberately fall back to the
        -- centering compatibility defaults, not stale publisher declarations.
        for _, group_id in ipairs({ "images", "centered", "flex_center", "center_line", "image_containers", "centered_images" }) do
            parameters[group_id] = image_settings[group_id]
        end
    end
    return parameters
end

function Generator.needsQuoteSync(css)
    if type(css) ~= "string" then return false end
    local parameters = Generator.parse(css)
    local quote_group = Generator.getGroup("quotes")
    local quote_values = parameters.quotes or {}
    local blockquote_values = parameters.blockquote or {}
    local bracket_values = parameters.bracket_text or {}
    local has_scope = css:find(Generator.TEXT_SCOPE_OVERRIDE_BEGIN, 1, true) ~= nil
    local has_quote_values = false
    for _, property in ipairs(quote_group.properties) do
        if quote_values[property] ~= nil and quote_values[property] ~= "" then
            has_quote_values = true
            break
        end
    end
    if has_quote_values and not has_scope then return true end
    -- Only legacy typography properties were mirrored into both old
    -- containers. Text color is a new shared property and must not trigger
    -- a permanent legacy-sync request.
    local legacy_shared_properties = { "font-family", "font-weight", "font-size", "line-height" }
    for _, property in ipairs(legacy_shared_properties) do
        local canonical = quote_values[property]
        if canonical ~= nil then
            if blockquote_values[property] ~= canonical or bracket_values[property] ~= canonical then
                return true
            end
        elseif blockquote_values[property] ~= nil or bracket_values[property] ~= nil then
            return true
        end
    end
    return false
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
    -- The visible Quotes page accepts typography plus legacy appearance values.
    -- Serialize appearance values through their dedicated scoped groups so
    -- Blockquote layout remains separate and Bracket Text receives shared
    -- background/shadow values without inventing a second editor page.
    local normalized_parameters = {}
    for group_id, values in pairs(parameters) do
        normalized_parameters[group_id] = {}
        if type(values) == "table" then
            for property, value in pairs(values) do
                normalized_parameters[group_id][property] = value
            end
        end
    end
    local quote_values = normalized_parameters.quotes or {}
    local appearance_properties = {
        ["text-indent"] = true, ["text-align"] = true, ["text-align-last"] = true,
        ["background-color"] = true, padding = true, ["box-sizing"] = true,
        ["max-width"] = true, ["box-shadow"] = true, border = true,
        ["border-radius"] = true, ["border-width"] = true,
        ["border-style"] = true, ["border-color"] = true,
    }
    for property, value in pairs(quote_values) do
        if appearance_properties[property] then
            normalized_parameters.blockquote_appearance = normalized_parameters.blockquote_appearance or {}
            normalized_parameters.blockquote_appearance[property] = value
            if property == "background-color" or property == "box-shadow" then
                normalized_parameters.bracket_text = normalized_parameters.bracket_text or {}
                normalized_parameters.bracket_text[property] = value
            end
            quote_values[property] = nil
        elseif property == "display" then
            normalized_parameters.bracket_text = normalized_parameters.bracket_text or {}
            normalized_parameters.bracket_text[property] = value
            quote_values[property] = nil
        elseif property == "margin" then
            normalized_parameters.blockquote = normalized_parameters.blockquote or {}
            normalized_parameters.blockquote[property] = value
            quote_values[property] = nil
        end
    end
    parameters = normalized_parameters
    local lines = {
        "/* " .. Generator.FORMAT_ID .. " v" .. Generator.FORMAT_VERSION .. " */",
        "/* Generated by Papa_KoReader Font-based CSS Generator. */",
        "",
    }
    -- Keep CSS output order compatible with earlier generated stylesheets.
    -- The on-screen editor order remains Generator.groups (Body first).
    local build_groups = {}
    local build_order = {
        "strong_em_paragraphs", "body", "headings", "topic_headings", "paragraph", "first_paragraph",
        "quote_paragraphs", "bold_class", "small_text", "center_line", "image_containers",
        "chapter_banner", "ending_images", "volume_cover", "sequence_blocks",
        "footnote_reference", "footnotes_container", "footnotes_heading", "footnotes_list", "footnotes_item", "back_link",
        "flex_center", "inline_bold", "inline_italic", "nested_emphasis", "blockquote", "blockquote_paragraph",
        "blockquote_strong_paragraph", "blockquote_em_paragraph",
        "blockquote_inline_strong", "blockquote_inline_em", "centered",
        "chapter_titles", "chapter_numbers", "images", "centered_images",
        "chapter_separators", "separator_images", "bracket_text", "quotes",
        "blockquote_appearance", "blockquote_spacing",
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
            if group.id == "nested_emphasis" and (value == nil or value == "") then
                value = "inherit"
            end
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
        do
            lines[#lines + 1] = "/* PAPA_GENERATOR_GROUP_LABEL:" .. group.id .. " */"
            if group.id == "inline_italic" or group.id == "blockquote_inline_em" then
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
    local css, err = appendCenteringOverride(table.concat(lines, "\n"), hasTextScopeParameters(parameters), parameters, hasParagraphEmphasisParameters(parameters))
    if not css then return nil, err end
    css, err = appendBlockquoteLayoutOverride(css)
    if not css then return nil, err end
    css, err = appendParagraphAfterBlockquoteSpacing(css, parameters.paragraph and parameters.paragraph["margin-top"])
    if not css then return nil, err end
    local appearance = parameters.blockquote_appearance or {}
    local legacy_quote = parameters.blockquote or {}
    local background = appearance["background-color"] or legacy_quote["background-color"]
    return appendBlockquoteBackgroundOverride(css, background)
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
    local clean_css, clean_err = stripCenteringOverride(css)
    if not clean_css then return nil, clean_err end
    css = clean_css
    local parameters = {}
    local read_groups = {}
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
                    -- Font family names are exposed without CSS quotes/priority.
                    -- Image compatibility values are likewise returned as plain
                    -- values because their dedicated override block owns priority.
                    if property == "font-family" then
                        value = value:gsub("%s*!important%s*$", "")
                    elseif group.id == "images" or group.id == "centered" or group.id == "flex_center"
                        or group.id == "center_line" or group.id == "image_containers"
                        or group.id == "centered_images" then
                        value = value:gsub("%s*!important%s*$", "")
                    end
                    if property == "font-family" then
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
    rebuilt, err = stripCenteringOverride(rebuilt)
    if not rebuilt then return nil, err end
    -- Newly introduced selector groups remain optional when reading older v4 files.
    for _, group in ipairs(Generator.groups) do
        if group.optional then
            local begin_marker = "/* BEGIN PAPA_GENERATOR_GROUP:" .. group.id .. " */"
            if not css:find(begin_marker, 1, true) then
                local label = "/* PAPA_GENERATOR_GROUP_LABEL:" .. group.id .. " */"
                local first = rebuilt:find(label, 1, true)
                local ending = rebuilt:find("/* END PAPA_GENERATOR_GROUP:" .. group.id .. " */", first or 1, true)
                if first and ending then
                    local after = rebuilt:find("\n\n", ending, true)
                    if after then rebuilt = rebuilt:sub(1, first - 1) .. rebuilt:sub(after + 2) end
                end
            end
        end
    end
    local original = css:gsub("%s+$", "")
    local expected = rebuilt:gsub("%s+$", "")
    if original ~= expected then
        return nil, _("This generated stylesheet was modified outside the supported parameters. It was left untouched.")
    end
    return parameters
end


-- Apply only explicitly changed properties to the source stylesheet.
-- The source is scanned without reserializing rules, so untouched bytes remain intact.
local function cssFindMatchingBrace(css, open_pos, limit)
    local depth, quote, escaped = 1, nil, false
    local i = open_pos + 1
    while i <= limit do
        local char = css:sub(i, i)
        local next_two = css:sub(i, i + 1)
        if quote then
            if escaped then
                escaped = false
            elseif char == "\\" then
                escaped = true
            elseif char == quote then
                quote = nil
            end
            -- The common increment at the bottom of the loop advances
            -- quoted characters too. Do not increment here as well, or every
            -- other character is skipped and a closing quote/brace may be missed.
        elseif next_two == "/*" then
            local comment_end = css:find("*/", i + 2, true)
            if not comment_end then return nil end
            i = comment_end + 2
        elseif char == "'" or char == '"' then
            quote = char
        elseif char == "{" then
            depth = depth + 1
        elseif char == "}" then
            depth = depth - 1
            if depth == 0 then return i end
        end
        i = i + 1
    end
    return nil
end

local function cssScanRules(css, first, last, rules)
    local i, segment_start = first, first
    local quote, escaped = nil, false
    while i <= last do
        local char = css:sub(i, i)
        local next_two = css:sub(i, i + 1)
        if quote then
            if escaped then
                escaped = false
            elseif char == "\\" then
                escaped = true
            elseif char == quote then
                quote = nil
            end
            -- Advance on every character inside quoted selector/prelude text.
            -- Without this increment, quoted attribute selectors trap the scan.
            i = i + 1
        elseif next_two == "/*" then
            local comment_end = css:find("*/", i + 2, true)
            if not comment_end then return nil, "Unterminated CSS comment." end
            i = comment_end + 2
        elseif char == "'" or char == '"' then
            quote = char
            i = i + 1
        elseif char == "{" then
            local close_pos = cssFindMatchingBrace(css, i, last)
            if not close_pos then return nil, "Unbalanced CSS rule block." end
            local prelude = css:sub(segment_start, i - 1)
            local clean_prelude = prelude:gsub("/%*.-%*/", " ")
            clean_prelude = clean_prelude:match("^%s*(.-)%s*$") or ""
            if clean_prelude ~= "" then
                if clean_prelude:match("^@") then
                    local ok, err = cssScanRules(css, i + 1, close_pos - 1, rules)
                    if not ok then return nil, err end
                else
                    rules[#rules + 1] = {
                        selectors = clean_prelude,
                        body_start = i + 1,
                        body_end = close_pos - 1,
                        close_pos = close_pos,
                    }
                end
            end
            i = close_pos + 1
            segment_start = i
        elseif char == ";" then
            segment_start = i + 1
            i = i + 1
        elseif char == "}" then
            return true
        else
            i = i + 1
        end
    end
    return true
end

local function cssReadDeclarations(css, rule)
    local declarations = {}
    local i, segment_start = rule.body_start, rule.body_start
    local quote, escaped, parens = nil, false, 0
    while i <= rule.body_end + 1 do
        local char = css:sub(i, i)
        local next_two = css:sub(i, i + 1)
        if i > rule.body_end then char = ";" end
        if quote then
            if escaped then
                escaped = false
            elseif char == "\\" then
                escaped = true
            elseif char == quote then
                quote = nil
            end
        elseif next_two == "/*" then
            local comment_end = css:find("*/", i + 2, true)
            if not comment_end or comment_end > rule.body_end then
                return nil, "Unterminated CSS comment inside a rule."
            end
            i = comment_end + 2
        elseif char == "'" or char == '"' then
            quote = char
        elseif char == "(" then
            parens = parens + 1
        elseif char == ")" then
            parens = math.max(0, parens - 1)
        elseif char == ";" and parens == 0 then
            local raw = css:sub(segment_start, i - 1)
            local rest = raw
            local prefix_length = 0
            -- Ignore leading whitespace/comments while locating the declaration,
            -- but keep their original bytes outside the edited property/value.
            while true do
                local whitespace = rest:match("^(%s*)") or ""
                prefix_length = prefix_length + #whitespace
                rest = rest:sub(#whitespace + 1)
                if rest:sub(1, 2) == "/*" then
                    local comment_end = rest:find("*/", 3, true)
                    if not comment_end then
                        return nil, "Unterminated CSS comment before a declaration."
                    end
                    prefix_length = prefix_length + comment_end + 1
                    rest = rest:sub(comment_end + 2)
                else
                    break
                end
            end
            local property, separator, value = rest:match("^([%w%-]+)(%s*:%s*)(.*)$")
            if property then
                local clean_value = value:gsub("%s+$", "")
                local value_start = segment_start + prefix_length + #property + #separator
                local value_end = value_start + #clean_value - 1
                declarations[#declarations + 1] = {
                    property = property:lower(),
                    value = clean_value,
                    start_pos = segment_start,
                    end_pos = i,
                    leading_length = prefix_length,
                    value_start = value_start,
                    value_end = value_end,
                }
            end
            -- Unknown CSS syntax is intentionally left untouched.
            segment_start = i + 1
        end
        i = i + 1
    end
    return declarations
end

local function cssGroupSelectorSet(group)
    local set = {}
    -- Only edit the group's explicit, narrowly-scoped selectors. parse_selectors
    -- are compatibility fallbacks for reading existing CSS values; treating
    -- them as editable selectors would let Paragraph edits rewrite a broad
    -- publisher rule such as "p", including p.strong and p.em.
    for _, selector in ipairs(group.selectors or {}) do set[selector] = true end
    return set
end

local function cssQuoteEditedValue(property, value)
    if property == "font-family" then
        return quoteFamily(value)
    end
    return value
end

-- Nested emphasis must always match the paragraph's computed font size,
-- even when an EPUB or an older tweak declared a smaller size on strong/em.
local function cssFormatEditedValue(group, property, value, original_value)
    local formatted = cssQuoteEditedValue(property, value)
    local force_important = (group.id == "nested_emphasis" and property == "font-size")
        or group.id == "quotes"
        or group.id == "blockquote_appearance"
        or group.id == "blockquote_spacing"
        -- Paragraph Space Before/After must resist publisher declarations.
        -- In edit mode these properties are often newly inserted into a rule
        -- that had no previous margin declaration, so inheriting the source
        -- rule's !important flag is not sufficient.
        or (group.id == "paragraph" and (property == "text-indent"
            or property == "margin-top" or property == "margin-bottom"))
        or (group.id == "strong_em_paragraphs" and (property == "text-indent"
            or property == "padding-left" or property == "padding-right" or property == "text-align"))
    local keep_important = original_value and original_value:match("!important%s*$") ~= nil
    if (force_important or keep_important) and not formatted:match("!important%s*$") then
        formatted = formatted .. " !important"
    end
    return formatted
end

local function readEditorOverrideParameters(css)
    local first = css:find(Generator.EDITOR_OVERRIDE_BEGIN, 1, true)
    local last = css:find(Generator.EDITOR_OVERRIDE_END, 1, true)
    if not first and not last then return {} end
    if not first or not last or last < first then
        return nil, _("The stylesheet contains an incomplete CSS Editor override block.")
    end
    local block = css:sub(first, last + #Generator.EDITOR_OVERRIDE_END - 1)
    local parameters = Generator.parse(block)
    -- The parser also exposes legacy compatibility groups whose selectors
    -- overlap the visible editor groups. Persist only the canonical UI groups
    -- (plus the two Quotes subsections) to avoid duplicating the same values
    -- into multiple rules on every subsequent save.
    for _, group in ipairs(Generator.groups) do
        if group.hidden and group.id ~= "blockquote_appearance" and group.id ~= "blockquote_spacing" then
            parameters[group.id] = nil
        end
    end
    return parameters
end

-- CSS Editor values represent explicit user intent. Keep them in one final,
-- replaceable block so later publisher declarations cannot silently win.
local function appendEditorOverride(css, parameters)
    local clean, strip_err = stripEditorOverride(css)
    if not clean then return nil, strip_err end
    local lines = { Generator.EDITOR_OVERRIDE_BEGIN }
    for _, group in ipairs(Generator.groups) do
        local values = (not group.hidden or group.id == "blockquote_appearance" or group.id == "blockquote_spacing")
            and parameters and parameters[group.id] or nil
        if values then
            local declarations = {}
            for _, property in ipairs(group.properties) do
                local value = values[property]
                if value ~= nil and value ~= "" and value ~= false then
                    local valid, validation_error = validateProperty(property, value)
                    if not valid then return nil, validation_error end
                    local formatted = cssQuoteEditedValue(property, value)
                    if not formatted:match("!important%s*$") then
                        formatted = formatted .. " !important"
                    end
                    declarations[#declarations + 1] = "    " .. property .. ": " .. formatted .. ";"
                end
            end
            if #declarations > 0 then
                -- Ensure explicit paragraph-emphasis settings outrank
                -- publisher selectors qualified by ancestor classes.
                local selectors = group.id == "strong_em_paragraphs"
                    and {
                        "p.strong:not(#papa-koreader-editor-never-match)",
                        "p.em:not(#papa-koreader-editor-never-match)",
                    }
                    or group.selectors
                lines[#lines + 1] = table.concat(selectors, ",\\n") .. " {"
                for _, declaration in ipairs(declarations) do
                    lines[#lines + 1] = declaration
                end
                lines[#lines + 1] = "}"
            end
        end
    end
    lines[#lines + 1] = Generator.EDITOR_OVERRIDE_END
    clean = clean:gsub("%s+$", "")
    if clean ~= "" then clean = clean .. "\n\n" end
    return clean .. table.concat(lines, "\n") .. "\n"
end

local function mergeEditorOverrideChanges(parameters, changes)
    for group_id, values in pairs(changes or {}) do
        parameters[group_id] = parameters[group_id] or {}
        for property, value in pairs(values) do
            if value == false or value == nil or value == "" then
                parameters[group_id][property] = nil
            else
                parameters[group_id][property] = value
            end
        end
    end
    return parameters
end

function Generator.applyChanges(original_css, changes, on_stage)
    local function stage(name, detail)
        if type(on_stage) == "function" then
            pcall(on_stage, name, detail)
        end
    end
    stage("entered", "bytes=" .. tostring(type(original_css) == "string" and #original_css or -1))
    local source_css = original_css
    if type(original_css) ~= "string" then
        return nil, _("The original stylesheet is not readable.")
    end
    -- Accept legacy/combined Quotes-page values while keeping block layout
    -- and inline bracket styling in their narrowly-scoped compatibility groups.
    local normalized_changes = {}
    for group_id, values in pairs(changes or {}) do
        normalized_changes[group_id] = {}
        for property, value in pairs(values) do
            normalized_changes[group_id][property] = value
        end
    end
    local quote_changes = normalized_changes.quotes or {}
    local appearance_properties = {
        ["text-indent"] = true, ["text-align"] = true, ["text-align-last"] = true,
        ["background-color"] = true, padding = true, ["box-sizing"] = true,
        ["max-width"] = true, ["box-shadow"] = true, border = true,
        ["border-radius"] = true, ["border-width"] = true,
        ["border-style"] = true, ["border-color"] = true,
    }
    local bracket_properties = { ["background-color"] = true, ["box-shadow"] = true, display = true }
    for property, value in pairs(quote_changes) do
        if property == "margin" then
            normalized_changes.blockquote = normalized_changes.blockquote or {}
            normalized_changes.blockquote[property] = value
            quote_changes[property] = nil
        elseif appearance_properties[property] then
            normalized_changes.blockquote_appearance = normalized_changes.blockquote_appearance or {}
            normalized_changes.blockquote_appearance[property] = value
            if bracket_properties[property] then
                normalized_changes.bracket_text = normalized_changes.bracket_text or {}
                normalized_changes.bracket_text[property] = value
            end
            quote_changes[property] = nil
        elseif property == "display" then
            normalized_changes.bracket_text = normalized_changes.bracket_text or {}
            normalized_changes.bracket_text[property] = value
            quote_changes[property] = nil
        end
    end
    changes = normalized_changes
    local editor_override_parameters, editor_override_err = readEditorOverrideParameters(source_css)
    if not editor_override_parameters then return nil, editor_override_err end
    editor_override_parameters = mergeEditorOverrideChanges(editor_override_parameters, changes)
    stage("strip-editor-override-begin")
    local clean_css, clean_err = stripEditorOverride(original_css)
    stage("strip-editor-override-end")
    if not clean_css then return nil, clean_err end
    stage("strip-centering-begin")
    clean_css, clean_err = stripCenteringOverride(clean_css)
    stage("strip-centering-end")
    if not clean_css then return nil, clean_err end
    stage("strip-text-scope-begin")
    clean_css, clean_err = stripTextScopeOverride(clean_css)
    stage("strip-text-scope-end")
    if not clean_css then return nil, clean_err end
    stage("strip-image-settings-begin")
    clean_css, clean_err = stripImageSettingsOverride(clean_css)
    stage("strip-image-settings-end")
    if not clean_css then return nil, clean_err end
    stage("strip-quote-layout-begin")
    clean_css, clean_err = stripMarkedBlocks(
        clean_css,
        Generator.BLOCKQUOTE_LAYOUT_OVERRIDE_BEGIN,
        Generator.BLOCKQUOTE_LAYOUT_OVERRIDE_END,
        _("The stylesheet contains an incomplete Block Quotes layout block.")
    )
    if not clean_css then return nil, clean_err end
    stage("strip-quote-layout-end", "bytes=" .. tostring(#clean_css))
    original_css = clean_css
    if type(changes) ~= "table" then
        local parsed = Generator.parse(original_css)
        local keep_text_scope = hasTextScopeParameters(parsed)
        local image_settings = imageSettingsForSave(source_css, parsed, nil)
        local css, append_err = appendCenteringOverride(original_css, keep_text_scope, image_settings, hasParagraphEmphasisParameters(parsed))
        if not css then return nil, append_err end
        stage("append-quote-layout-begin")
    css, append_err = appendBlockquoteLayoutOverride(css, parsed)
    stage("append-quote-layout-end")
        if not css then return nil, append_err end
        stage("append-paragraph-spacing-begin")
    css, append_err = appendParagraphAfterBlockquoteSpacing(css, parsed.paragraph and parsed.paragraph["margin-top"])
    stage("append-paragraph-spacing-end")
        if not css then return nil, append_err end
        css, append_err = finalizeQuoteBackground(css, nil, false, parsed)
        if not css then return nil, append_err end
        return appendEditorOverride(css, editor_override_parameters)
    end

    local rules = {}
    stage("scan-rules-begin", "bytes=" .. tostring(#original_css))
    local scanned, scan_err = cssScanRules(original_css, 1, #original_css, rules)
    stage("scan-rules-end", "ok=" .. tostring(scanned) .. "; rules=" .. tostring(#rules))
    if not scanned then
        return nil, _(scan_err or "Could not safely scan the original CSS.")
    end

    local patches, appended = {}, {}
    local has_changes = false
    for _, group in ipairs(Generator.groups) do
        local group_changes = changes[group.id]
        if group_changes then
            for _, property in ipairs(group.properties) do
                if group_changes[property] ~= nil then
                    has_changes = true
                    break
                end
            end
        end
        if has_changes then break end
    end
    if not has_changes then
        local parsed = Generator.parse(original_css)
        local keep_text_scope = hasTextScopeParameters(parsed) or hasQuoteChanges(changes)
        local image_settings = imageSettingsForSave(source_css, parsed, changes)
        local css, append_err = appendCenteringOverride(original_css, keep_text_scope, image_settings, hasParagraphEmphasisParameters(parsed))
        if not css then return nil, append_err end
        css, append_err = appendBlockquoteLayoutOverride(css, parsed)
        if not css then return nil, append_err end
        css, append_err = appendParagraphAfterBlockquoteSpacing(css, parsed.paragraph and parsed.paragraph["margin-top"])
        if not css then return nil, append_err end
        local appearance_change = changes.blockquote_appearance and changes.blockquote_appearance["background-color"]
        local legacy_change = changes.blockquote and changes.blockquote["background-color"]
        local explicit_change = appearance_change
        if explicit_change == nil then explicit_change = legacy_change end
        local explicitly_cleared = appearance_change == false or legacy_change == false
        css, append_err = finalizeQuoteBackground(css, explicit_change ~= false and explicit_change or nil, explicitly_cleared, parsed)
        if not css then return nil, append_err end
        return appendEditorOverride(css, editor_override_parameters)
    end

    for group_index, group in ipairs(Generator.groups) do
        local group_changes = changes[group.id]
        if group_changes then stage("group-begin", group.id) end
        if group_changes then
            local selected_properties = {}
            for selected_property_index, property in ipairs(group.properties) do
                if group_changes[property] ~= nil then
                    selected_properties[#selected_properties + 1] = property
                end
            end
            if #selected_properties > 0 then
                local selector_set = cssGroupSelectorSet(group)
                local candidates, represented = {}, {}
                -- Inline emphasis selectors may overlap legacy rules such as
                -- "strong, em" and "em, i". Patch an existing group-only rule
                -- when available. If the source rule is shared with another
                -- group, append one narrowly-scoped rule; subsequent edits
                -- will find and update that rule instead of appending again.
                local append_inline_group = false
                local important_properties = {}
                for rule_index, rule in ipairs(rules) do
                    local selectors = cssSplitSelectors(rule.selectors)
                    local has_group_selector, all_in_group = false, true
                    for selector_index, selector in ipairs(selectors) do
                        if selector_set[selector] then
                            has_group_selector = true
                        else
                            all_in_group = false
                        end
                    end
                    if has_group_selector then
                        local declarations, declaration_err = cssReadDeclarations(original_css, rule)
                        if not declarations then return nil, declaration_err end
                        for _, declaration in ipairs(declarations) do
                            if declaration.value:match("!important%s*$") then
                                important_properties[declaration.property] = true
                            end
                        end
                    end
                    if not append_inline_group and has_group_selector and all_in_group then
                        -- A rule shared with selectors outside this editor group must
                        -- remain untouched. A later, narrowly-scoped rule for this
                        -- group is appended below, so editing strong never changes em.
                        for selector_index, selector in ipairs(selectors) do
                            represented[selector] = true
                        end
                        candidates[#candidates + 1] = rule
                    end
                end

                local insertions = {}
                for selected_index, property in ipairs(selected_properties) do
                    local value = group_changes[property]
                    if value ~= false then
                        local valid, validation_error = validateProperty(property, value)
                        if not valid then return nil, validation_error end
                    end

                    for candidate_index, rule in ipairs(candidates) do
                        local declarations, declaration_err = cssReadDeclarations(original_css, rule)
                        if not declarations then return nil, declaration_err end
                        local found = {}
                        for declaration_index, declaration in ipairs(declarations) do
                            if declaration.property == property then
                                found[#found + 1] = declaration
                            end
                        end

                        if value == false then
                            for found_index, declaration in ipairs(found) do
                                patches[#patches + 1] = {
                                    start_pos = declaration.start_pos + (declaration.leading_length or 0),
                                    end_pos = declaration.end_pos,
                                    text = "",
                                }
                            end
                        elseif #found > 0 then
                            for missing_selector_index, declaration in ipairs(found) do
                                local formatted = cssFormatEditedValue(group, property, value, declaration.value)
                                -- A comment embedded in a declaration value is ambiguous:
                                -- refuse the edit rather than deleting or relocating it.
                                if declaration.value:find("/*", 1, true) then
                                    return nil, _("Cannot safely edit a declaration containing an inline CSS comment.")
                                end
                                patches[#patches + 1] = {
                                    start_pos = declaration.value_start,
                                    end_pos = declaration.value_end,
                                    text = formatted,
                                }
                            end
                        else
                            insertions[rule.close_pos] = insertions[rule.close_pos] or {}
                            insertions[rule.close_pos][#insertions[rule.close_pos] + 1] =
                                "    " .. property .. ": " .. cssFormatEditedValue(group, property, value) .. ";"
                        end
                    end
                end

                for close_pos, declarations in pairs(insertions) do
                    patches[#patches + 1] = {
                        start_pos = close_pos,
                        end_pos = close_pos - 1,
                        text = "\n" .. table.concat(declarations, "\n") .. "\n",
                    }
                end

                -- A selector absent from the source needs a narrowly-scoped rule.
                -- Existing selectors are left in their original rules.
                local missing = {}
                for missing_property_index, selector in ipairs(group.selectors or {}) do
                    if not represented[selector] then
                        local needs_rule = false
                        for unused_index, property in ipairs(selected_properties) do
                            if group_changes[property] ~= false then
                                needs_rule = true
                                break
                            end
                        end
                        if needs_rule then missing[#missing + 1] = selector end
                    end
                end
                if #missing > 0 then
                    local declarations = {}
                    for unused_index, property in ipairs(selected_properties) do
                        local value = group_changes[property]
                        if value ~= false then
                            local formatted = cssFormatEditedValue(group, property, value)
                            if important_properties[property] and not formatted:match("!important%s*$") then
                                formatted = formatted .. " !important"
                            end
                            declarations[#declarations + 1] = "    " .. property .. ": " .. formatted .. ";"
                        end
                    end
                    if #declarations > 0 then
                        appended[#appended + 1] = table.concat(missing, ",\n") .. " {\n"
                            .. table.concat(declarations, "\n") .. "\n}"
                    end
                end
            end
        end
        if group_changes then stage("group-end", group.id) end
    end

    stage("patches-ready", "patches=" .. tostring(#patches) .. "; appended=" .. tostring(#appended))
    table.sort(patches, function(a, b)
        if a.start_pos == b.start_pos then return a.end_pos > b.end_pos end
        return a.start_pos > b.start_pos
    end)
    local result = original_css
    for unused_index, patch in ipairs(patches) do
        result = result:sub(1, patch.start_pos - 1) .. patch.text .. result:sub(patch.end_pos + 1)
    end
    if #appended > 0 then
        local separator = result:match("%s$") and "\n" or "\n\n"
        result = result .. separator .. table.concat(appended, "\n\n") .. "\n"
    end
    -- Parse the patched source once. All compatibility overrides below are
    -- derived from this same parameter snapshot, avoiding repeated full scans
    -- of the stylesheet on the UI thread.
    stage("parse-patched-begin", "bytes=" .. tostring(#result))
    local parsed = Generator.parse(result)
    stage("parse-patched-end")
    local keep_text_scope = hasTextScopeParameters(parsed) or hasQuoteChanges(changes)
    local image_settings = imageSettingsForSave(original_css, parsed, changes)
    stage("append-centering-begin")
    local css, append_err = appendCenteringOverride(result, keep_text_scope, image_settings, hasParagraphEmphasisParameters(parsed))
    stage("append-centering-end")
    if not css then return nil, append_err end
    css, append_err = appendBlockquoteLayoutOverride(css, parsed)
    if not css then return nil, append_err end
    css, append_err = appendParagraphAfterBlockquoteSpacing(css, parsed.paragraph and parsed.paragraph["margin-top"])
    if not css then return nil, append_err end
    local appearance_change = changes.blockquote_appearance and changes.blockquote_appearance["background-color"]
    local legacy_change = changes.blockquote and changes.blockquote["background-color"]
    local explicit_change = appearance_change
    if explicit_change == nil then explicit_change = legacy_change end
    local explicitly_cleared = appearance_change == false or legacy_change == false
    css, append_err = finalizeQuoteBackground(css, explicit_change ~= false and explicit_change or nil, explicitly_cleared, parsed)
    if not css then return nil, append_err end
    return appendEditorOverride(css, editor_override_parameters)
end

return Generator