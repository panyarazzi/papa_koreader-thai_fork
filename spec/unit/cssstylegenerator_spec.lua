-- Regression coverage for the versioned parameter-to-CSS pipeline.
describe("Font-based CSS generator", function()
    setup(function()
        require("commonrequire")
    end)

    local function getGenerator()
        return require("apps/reader/modules/cssstylegenerator")
    end

    it("generates p.strong and p.em as one shared paragraph group", function()
        local generator = getGenerator()
        local css = assert(generator.build({
            strong_em_paragraphs = {
                ["font-family"] = "FC Hype [Non-commercial use]",
                ["font-weight"] = "700",
                ["font-size"] = "1em",
                ["line-height"] = "1.9",
                ["text-indent"] = "0",
                ["padding-left"] = "0.5em",
                ["padding-right"] = "0.5em",
                ["text-align"] = "justify",
            },
        }))

        assert.is_true(css:find("p.strong,\np.em {", 1, true) ~= nil)
        assert.is_true(css:find('font-family: "FC Hype [Non-commercial use]" !important;', 1, true) ~= nil)
        assert.is_true(css:find("font-weight: 700 !important;", 1, true) ~= nil)
        assert.is_true(css:find("text-indent: 0 !important;", 1, true) ~= nil)
        assert.is_true(css:find("padding-left: 0.5em !important;", 1, true) ~= nil)
        assert.is_true(css:find("padding-right: 0.5em !important;", 1, true) ~= nil)
        assert.is_true(css:find("text-align: justify !important;", 1, true) ~= nil)
    end)

    it("keeps the zero indent and side padding controls exclusive to p.strong and p.em", function()
        local generator = getGenerator()
        local paragraph_group = generator.getGroup("paragraph")
        local strong_em_group = generator.getGroup("strong_em_paragraphs")
        assert.is_not_nil(strong_em_group)
        local strong_em_properties = table.concat(strong_em_group.properties, ",")
        assert.is_true(strong_em_properties:find("text%-indent") ~= nil)
        assert.is_true(strong_em_properties:find("padding%-left") ~= nil)
        assert.is_true(strong_em_properties:find("padding%-right") ~= nil)
        assert.is_true(strong_em_properties:find("text%-align") ~= nil)
        assert.is_nil(table.concat(paragraph_group.selectors, ","):find("p%.strong"))
        assert.is_nil(table.concat(paragraph_group.selectors, ","):find("p%.em"))
        assert.is_true(generator.validateProperty("padding-left", "0.5em"))
        assert.is_true(generator.validateProperty("padding-right", "0.5em"))
        assert.is_nil(generator.validateProperty("padding-left", "0.5"))
    end)

    it("reads and edits the special paragraph indent without changing ordinary or first paragraphs", function()
        local generator = getGenerator()
        local original = table.concat({
            "p { text-indent: 2em; }",
            "body p:first-of-type { text-indent: 0.5em; }",
            "p.strong { text-indent: 0; }",
            "p.em { text-indent: 0; }",
        }, "\n")
        local parsed = generator.parse(original)
        assert.equals("2em", parsed.paragraph["text-indent"])
        assert.equals("0", parsed.strong_em_paragraphs["text-indent"])

        local updated = assert(generator.applyChanges(original, {
            strong_em_paragraphs = {
                ["text-indent"] = "0",
                ["padding-left"] = "0.5em",
                ["padding-right"] = "0.5em",
                ["text-align"] = "justify",
            },
        }))
        assert.is_true(updated:find("p { text-indent: 2em; }", 1, true) ~= nil)
        assert.is_true(updated:find("body p:first-of-type { text-indent: 0.5em; }", 1, true) ~= nil)
        assert.is_true(updated:find("p.strong { text-indent: 0 !important;", 1, true) ~= nil)
        assert.is_true(updated:find("p.em { text-indent: 0 !important;", 1, true) ~= nil)
        assert.is_true(updated:find("padding-left: 0.5em !important;", 1, true) ~= nil)
        assert.is_true(updated:find("padding-right: 0.5em !important;", 1, true) ~= nil)
        assert.is_true(updated:find("text-align: justify !important;", 1, true) ~= nil)
    end)

    it("keeps bold and italic inline selectors paired in separate groups", function()
        local generator = getGenerator()
        local css = assert(generator.build({
            inline_bold = { ["font-family"] = "Sarabun", ["font-weight"] = "500" },
            inline_italic = { ["font-family"] = "DB Sathorn X", ["font-weight"] = "400" },
        }))

        assert.is_true(css:find("strong,\nb {", 1, true) ~= nil)
        assert.is_true(css:find("em,\ni {", 1, true) ~= nil)
        assert.is_true(css:find('font-family: "Sarabun" !important;', 1, true) ~= nil)
        assert.is_true(css:find('font-family: "DB Sathorn X" !important;', 1, true) ~= nil)
        assert.is_true(css:find("/* BEGIN PAPA_GENERATOR_GROUP:inline_bold */", 1, true) ~= nil)
        assert.is_true(css:find("/* BEGIN PAPA_GENERATOR_GROUP:inline_italic */", 1, true) ~= nil)
        assert.is_true(css:find("Preserve original EPUB italic styling. Do not force font-style.", 1, true) ~= nil)
        assert.is_true(css:find("p.em {\n    font-style: italic !important;", 1, true) ~= nil)
        assert.is_nil(css:find("em, i {\n    font-style:", 1, true))
        assert.is_true(css:find("PAPA_KOREADER_TEXT_SCOPE_OVERRIDE_BEGIN", 1, true) ~= nil)
    end)

    it("reads legacy strong and b together, and em and i together", function()
        local generator = getGenerator()
        local parsed = generator.parse(table.concat({
            "p.strong, p.em { font-size: 1.1em; }",
            "strong, b { font-family: A; font-weight: 700; }",
            "em, i { font-family: B; font-weight: 300; }",
        }, "\n"))

        assert.equals("1.1em", parsed.strong_em_paragraphs["font-size"])
        assert.equals("A", parsed.inline_bold["font-family"])
        assert.equals("700", parsed.inline_bold["font-weight"])
        assert.equals("B", parsed.inline_italic["font-family"])
        assert.equals("300", parsed.inline_italic["font-weight"])
    end)

    it("round-trips generated selector parameters", function()
        local generator = getGenerator()
        local original = {
            paragraph = {
                ["font-family"] = "TH Sarabun New",
                ["font-weight"] = "400",
                ["font-size"] = "1.1em",
                ["line-height"] = "1.7",
                ["text-indent"] = "2em",
            },
            inline_italic = {
                ["font-family"] = "FC Hype [Non-commercial use]",
                ["font-weight"] = "300",
                ["font-size"] = "1.05em",
                ["line-height"] = "1.8",
            },
        }
        local css = assert(generator.build(original))
        local restored = assert(generator.read(css))

        assert.equals("TH Sarabun New", restored.paragraph["font-family"])
        assert.equals("400", restored.paragraph["font-weight"])
        assert.equals("1.1em", restored.paragraph["font-size"])
        assert.equals("1.7", restored.paragraph["line-height"])
        assert.equals("2em", restored.paragraph["text-indent"])
        assert.equals("FC Hype [Non-commercial use]", restored.inline_italic["font-family"])
        assert.equals("300", restored.inline_italic["font-weight"])
        assert.equals("1.05em", restored.inline_italic["font-size"])
        assert.equals("1.8", restored.inline_italic["line-height"])
    end)

    it("reads supported declarations inside nested at-rules", function()
        local generator = getGenerator()
        local css = table.concat({
            "@media screen and (min-width: 600px) {",
            "    p { font-size: 1.25em; line-height: 1.8; text-indent: 2em; }",
            "    body { font-family: 'TH Sarabun New'; }",
            "}",
            "@supports (display: grid) {",
            "    h1, h2, h3, h4, h5, h6 { font-weight: 700; }",
            "}",
        }, "\n")
        local parsed = generator.parse(css)
        assert.equals("1.25em", parsed.paragraph["font-size"])
        assert.equals("1.8", parsed.paragraph["line-height"])
        assert.equals("2em", parsed.paragraph["text-indent"])
        assert.equals("TH Sarabun New", parsed.body["font-family"])
        assert.equals("700", parsed.headings["font-weight"])
    end)

    it("splits selectors only on commas outside functions and attribute selectors", function()
        local generator = getGenerator()
        local css = table.concat({
            ':is(.chapter-title, .chapter-heading), p { text-indent: 3em; }',
            'p[data-label="one,two"], p { line-height: 1.9; }',
        }, "\n")
        local parsed = generator.parse(css)
        assert.equals("3em", parsed.paragraph["text-indent"])
        assert.equals("1.9", parsed.paragraph["line-height"])
    end)

    it("preserves a comma-separated font-family fallback stack", function()
        local generator = getGenerator()
        local original = {
            paragraph = {
                ["font-family"] = "Sarabun, TH Sarabun New, sans-serif",
            },
        }
        local css = assert(generator.build(original))
        assert.is_true(css:find('font-family: "Sarabun", "TH Sarabun New", sans-serif !important;', 1, true) ~= nil)
        local restored = assert(generator.read(css))
        assert.equals("Sarabun, TH Sarabun New, sans-serif", restored.paragraph["font-family"])
        assert.equals("Sarabun.css", generator.getDefaultFilename(original))
    end)

    it("refuses to treat arbitrary CSS as a generated file", function()
        local generator = getGenerator()
        assert.is_false(generator.isGenerated("p { font-size: 1em; }"))
        local parameters, err = generator.read("p { font-size: 1em; }")
        assert.is_nil(parameters)
        assert.is_not_nil(err)
    end)

    it("rejects unsafe declaration values and unitless paragraph indentation", function()
        local generator = getGenerator()
        local css, err = generator.build({
            paragraph = { ["font-weight"] = "700; color: red" },
        })
        assert.is_nil(css)
        assert.is_not_nil(err)

        css, err = generator.build({
            paragraph = { ["text-indent"] = "2" },
        })
        assert.is_nil(css)
        assert.is_not_nil(err)

        css, err = generator.build({
            paragraph = { ["text-indent"] = "2em" },
        })
        assert.is_not_nil(css)
        assert.is_nil(err)
    end)

    it("requires the generator header at the start and refuses unmodeled edits", function()
        local generator = getGenerator()
        local marker = "/* papa-koreader-font-style v2 */"
        assert.is_false(generator.isGenerated("p { font-size: 1em; }\n" .. marker))
        local css = assert(generator.build({
            paragraph = { ["font-family"] = "TH Sarabun New", ["font-size"] = "1em" },
        }))
        assert.is_true(generator.isGenerated(css))
        local parameters = assert(generator.read(css))
        assert.equals("TH Sarabun New", parameters.paragraph["font-family"])
        local modified = css .. "\np { color: red; }"
        local restored, err = generator.read(modified)
        assert.is_nil(restored)
        assert.is_not_nil(err)
    end)

    it("validates common CSS property values before accepting generator input", function()
        local generator = getGenerator()
        assert.is_true(generator.validateProperty("font-weight", "400"))
        assert.is_true(generator.validateProperty("font-weight", "700"))
        assert.is_nil(generator.validateProperty("font-weight", "1001"))
        assert.is_true(generator.validateProperty("line-height", "1.9"))
        assert.is_true(generator.validateProperty("text-indent", "2em"))
        assert.is_true(generator.validateProperty("text-indent", "0"))
        assert.is_nil(generator.validateProperty("text-indent", "2"))
        assert.is_true(generator.validateProperty("text-align", "justify"))
        assert.is_nil(generator.validateProperty("text-align", "sideways"))
        assert.is_nil(generator.validateProperty("hyphens", "yes"))
    end)


    it("keeps Nested Emphasis internal instead of exposing an unexplained editor group", function()
        local generator = getGenerator()
        local group = generator.getGroup("nested_emphasis")
        assert.is_not_nil(group)
        assert.is_true(group.hidden)
    end)

    it("protects nested typography in p.strong, p.em, Quotes and Bracketing", function()
        local generator = getGenerator()
        local css = assert(generator.build({
            strong_em_paragraphs = {
                ["font-family"] = "FC Hype",
                ["font-size"] = "1.1em",
                ["line-height"] = "1.8",
            },
            quotes = {
                ["font-family"] = "Noto Sans Thai",
                ["font-size"] = "1em",
            },
        }))

        assert.is_true(css:find("p.strong *, p.em * {", 1, true) ~= nil)
        assert.is_true(css:find("font-family: inherit !important;", 1, true) ~= nil)
        assert.is_true(css:find("font-size: inherit !important;", 1, true) ~= nil)
        assert.is_true(css:find("line-height: inherit !important;", 1, true) ~= nil)
        assert.is_true(css:find("p.strong strong, p.strong b, p.em strong, p.em b {", 1, true) ~= nil)
        assert.is_true(css:find("font-weight: bold !important;", 1, true) ~= nil)
        assert.is_true(css:find("p.strong em, p.strong i, p.em em, p.em i {", 1, true) ~= nil)
        -- p.em retains its semantic italic state, but the generic em/i group
        -- must not force font-style on EPUB emphasis.
        assert.is_true(css:find("p.em, p.em > *, p.em span.bracket-text, p.em span.bracket-text * {", 1, true) ~= nil)
        local inline_italic_rule = assert(css:match("em,%s*i%s*{(.-)}"))
        assert.is_nil(inline_italic_rule:find("font-style:", 1, true))
        assert.is_true(css:find("blockquote *:not(#papa-koreader-text-scope-never-match)", 1, true) ~= nil)
        assert.is_true(css:find("span.bracket-text *:not(#papa-koreader-text-scope-never-match)", 1, true) ~= nil)
    end)

    it("always protects nested em sizing even when only the global Italic Text group is configured", function()
        local generator = getGenerator()
        local css = assert(generator.build({
            inline_italic = {
                ["font-size"] = "0.8em",
            },
        }))
        assert.is_true(css:find("PAPA_KOREADER_TEXT_SCOPE_OVERRIDE_BEGIN", 1, true) ~= nil)
        assert.is_true(css:find("p.strong *, p.em * {", 1, true) ~= nil)
        assert.is_true(css:find("font-size: inherit !important;", 1, true) ~= nil)
        assert.is_true(css:find("p.strong em, p.strong i, p.em em, p.em i {", 1, true) ~= nil)
    end)

    it("adds the paragraph text-scope compatibility block when editing legacy p.strong or p.em styles", function()
        local generator = getGenerator()
        local original = "p.strong, p.em { font-family: A; font-size: 1em; }"
        local updated, err = generator.applyChanges(original, {
            strong_em_paragraphs = { ["font-size"] = "1.1em" },
        })
        assert.is_nil(err)
        assert.is_true(updated:find("PAPA_KOREADER_TEXT_SCOPE_OVERRIDE_BEGIN", 1, true) ~= nil)
        assert.is_true(updated:find("p.strong *, p.em * {", 1, true) ~= nil)
        assert.is_true(updated:find("p.strong strong, p.strong b, p.em strong, p.em b {", 1, true) ~= nil)
    end)

    it("keeps nested Strong and Em text at the paragraph font size in both paragraph types", function()
        local generator = getGenerator()
        local css = assert(generator.build({}))
        assert.is_true(css:find("p.em strong", 1, true) ~= nil)
        assert.is_true(css:find("p.em em", 1, true) ~= nil)
        assert.is_true(css:find("p.strong strong", 1, true) ~= nil)
        assert.is_true(css:find("p.strong em", 1, true) ~= nil)
        assert.is_true(css:find("blockquote p.em strong", 1, true) ~= nil)
        assert.is_true(css:find("blockquote p.strong em", 1, true) ~= nil)
        assert.is_true(css:find("font-size: inherit !important;", 1, true) ~= nil)
        -- Generated CSS is intentionally formatted across multiple lines.
        assert.is_true(css:find("\n", 1, true) ~= nil)
    end)

    it("safely edits strong and em when the source combines their selectors", function()
        local generator = getGenerator()
        local original = "strong, em { font-size: 0.8em; color: red; }"
        local updated, err = generator.applyChanges(original, {
            inline_bold = { ["font-size"] = "1.1em" },
        })

        assert.is_nil(err)
        assert.is_true(updated:find("strong, em { font-size: 0.8em; color: red; }", 1, true) ~= nil)
        assert.is_true(updated:find("strong {", 1, true) ~= nil)
        assert.is_true(updated:find("font-size: 1.1em;", 1, true) ~= nil)
        assert.is_nil(updated:find("em {\n    font-size: 1.1em;", 1, true))
    end)

    it("writes all edited Italic properties after overlapping legacy em rules", function()
        local generator = getGenerator()
        local original = table.concat({
            "strong, em { font-family: \"Noto Sans Thai\" !important; font-weight: 400 !important; }",
            "em, i {",
            "    font-family: \"FC Hype [Non-commercial use]\";",
            "    font-weight: 300;",
            "    font-size: 1rem;",
            "    line-height: 1.3;",
            "}",
        }, "\n")
        local updated, err = generator.applyChanges(original, {
            inline_italic = {
                ["font-family"] = "DB Wittayu X",
                ["font-weight"] = "500",
                ["font-size"] = "1.25rem",
                ["line-height"] = "1.6",
            },
        })

        assert.is_nil(err)
        assert.is_true(updated:find("strong, em { font-family: \"Noto Sans Thai\" !important; font-weight: 400 !important; }", 1, true) ~= nil)
        assert.is_true(updated:find("em {", 1, true) ~= nil)
        assert.is_true(updated:find('font-family: "DB Wittayu X" !important;', 1, true) ~= nil)
        assert.is_true(updated:find("font-weight: 500 !important;", 1, true) ~= nil)
        assert.is_true(updated:find("font-size: 1.25rem;", 1, true) ~= nil)
        assert.is_true(updated:find("line-height: 1.6;", 1, true) ~= nil)
        local mixed_rule = updated:match("strong, em {([^}]*)}")
        assert.is_not_nil(mixed_rule)
        assert.is_nil(mixed_rule:find('font-family: "DB Wittayu X";', 1, true))
    end)

    it("splits legacy mixed strong and em rules into the PapaKoReader bold and italic groups on edit", function()
        local generator = getGenerator()
        local original = "strong, em { font-size: 0.8em; color: red; }"
        local updated, err = generator.applyChanges(original, {
            inline_bold = { ["font-size"] = "1.1em" },
            inline_italic = { ["font-size"] = "1.2em" },
        })

        assert.is_nil(err)
        assert.is_true(updated:find("strong, em { font-size: 0.8em; color: red; }", 1, true) ~= nil)
        assert.is_true(updated:find("strong {", 1, true) ~= nil)
        assert.is_true(updated:find("em {", 1, true) ~= nil)
        assert.is_true(updated:find("font-size: 1.1em;", 1, true) ~= nil)
        assert.is_true(updated:find("font-size: 1.2em;", 1, true) ~= nil)
    end)

    it("updates only the selected nested emphasis declaration in the original CSS", function()
        local generator = getGenerator()
        local original = table.concat({
            "p.em strong, p.em em {",
            "    font-size: 0.8em;",
            "    color: red;",
            "}",
            "p.strong strong { font-size: 0.75em; font-weight: 700; }",
            "p.strong em { font-size: 0.7em; }",
        }, "\n")
        local updated, err = generator.applyChanges(original, {
            nested_emphasis = { ["font-size"] = "inherit" },
        })
        assert.is_nil(err)
        assert.is_true(updated:find("font-size: inherit !important;", 1, true) ~= nil)
        assert.is_true(updated:find("color: red;", 1, true) ~= nil)
        assert.is_true(updated:find("font-weight: 700;", 1, true) ~= nil)
        assert.is_nil(updated:find("font-size: 0.8em;", 1, true))
        assert.is_nil(updated:find("font-size: 0.75em;", 1, true))
        assert.is_nil(updated:find("font-size: 0.7em;", 1, true))
    end)

    it("adds missing nested emphasis selectors without replacing original rules", function()
        local generator = getGenerator()
        local original = table.concat({
            "p.em strong { font-size: 0.8em; color: red; }",
            "p.strong em { font-weight: 700; }",
        }, "\n")
        local updated, err = generator.applyChanges(original, {
            nested_emphasis = { ["font-size"] = "inherit" },
        })
        assert.is_nil(err)
        assert.is_true(updated:find("p.em strong { font-size: inherit !important; color: red; }", 1, true) ~= nil)
        assert.is_true(updated:find("p.strong em {", 1, true) ~= nil)
        assert.is_true(updated:find("font-size: inherit !important;", 1, true) ~= nil)
        assert.is_true(updated:find("p.em em", 1, true) ~= nil)
        assert.is_true(updated:find("p.strong strong", 1, true) ~= nil)
        assert.is_true(updated:find("blockquote p.em strong", 1, true) ~= nil)
        assert.is_true(updated:find("blockquote p.strong em", 1, true) ~= nil)
        assert.is_true(updated:find("color: red;", 1, true) ~= nil)
        assert.is_true(updated:find("font-weight: 700;", 1, true) ~= nil)
    end)

    it("forces nested emphasis overrides to be important when updating and appending rules", function()
        local generator = getGenerator()
        local original = table.concat({
            "p.em strong { font-size: 0.8em; color: red; }",
            "p.strong em { font-size: 0.7em !important; }",
        }, "\n")
        local updated, err = generator.applyChanges(original, {
            nested_emphasis = { ["font-size"] = "inherit" },
        })
        assert.is_nil(err)
        assert.is_true(updated:find("font-size: inherit !important;", 1, true) ~= nil)
        assert.is_true(updated:find("color: red;", 1, true) ~= nil)
        assert.is_true(updated:find("blockquote p.em strong", 1, true) ~= nil)
        assert.is_true(updated:find("blockquote p.strong em", 1, true) ~= nil)
    end)

    it("preserves surrounding CSS comments and refuses ambiguous inline comments", function()
        local generator = getGenerator()
        local original = table.concat({
            "p.em strong {",
            "    /* keep before declaration */",
            "    font-size: 0.8em;",
            "    color: red; /* keep after declaration */",
            "}",
        }, "\n")
        local updated, err = generator.applyChanges(original, {
            nested_emphasis = { ["font-size"] = "inherit" },
        })
        assert.is_nil(err)
        assert.is_true(updated:find("/* keep before declaration */", 1, true) ~= nil)
        assert.is_true(updated:find("/* keep after declaration */", 1, true) ~= nil)
        assert.is_true(updated:find("font-size: inherit !important;", 1, true) ~= nil)

        local ambiguous = "p.em strong { font-size: 0.8em /* preserve me */; }"
        local refused, refusal_error = generator.applyChanges(ambiguous, {
            nested_emphasis = { ["font-size"] = "inherit" },
        })
        assert.is_nil(refused)
        assert.is_not_nil(refusal_error)
        assert.is_true(ambiguous:find("/* preserve me */", 1, true) ~= nil)
    end)

    it("keeps unrelated selectors intact and appends a narrow nested rule", function()
        local generator = getGenerator()
        local original = "p.strong strong, .special strong { font-size: 0.8em; }"
        local updated, err = generator.applyChanges(original, {
            nested_emphasis = { ["font-size"] = "inherit" },
        })
        assert.is_nil(err)
        assert.is_true(updated:find(original, 1, true) ~= nil)
        assert.is_not_nil(updated:find("p.strong strong", #original + 1, true))
        assert.is_not_nil(updated:find("font-size: inherit !important;", #original + 1, true))
    end)

    it("derives a filename from the main paragraph font and preserves Thai names", function()
        local generator = getGenerator()
        assert.equals("FC Hype [Non-commercial use].css", generator.getDefaultFilename({
            paragraph = { ["font-family"] = "FC Hype [Non-commercial use]" },
        }))
        assert.equals("ฟอนต์ไทย.css", generator.getDefaultFilename({
            paragraph = { ["font-family"] = "ฟอนต์ไทย" },
        }))
    end)
    it("uses one Quotes group for Blockquotes and Bracket Text", function()
        local generator = getGenerator()
        local generated = assert(generator.build({
            quotes = {
                ["font-family"] = "Sarabun",
                ["font-weight"] = "400",
                ["font-size"] = "1.2em",
                ["line-height"] = "1.6",
            },
            blockquote_appearance = {
                ["background-color"] = "#eeeeee",
                ["padding"] = "0.5em",
                ["box-shadow"] = "2px 2px 8px #ccc",
                ["border"] = "1px solid #cccccc",
            },
            inline_italic = { ["font-family"] = "Noto Sans Thai", ["font-weight"] = "400" },
        }))
        assert.is_true(generator.getGroup("blockquote").hidden)
        assert.is_true(generator.getGroup("bracket_text").hidden)
        -- Blockquote containers and bracket text must share one Quotes rule.
        assert.is_true(generated:match("blockquote,%s*%.blockquote,%s*%.quote,.-span%.bracket%-text%s*{") ~= nil)
        assert.is_true(generated:find('font-family: "Sarabun" !important;', 1, true) ~= nil)
        assert.is_true(generated:find("background-color: #eeeeee !important;", 1, true) ~= nil)
        assert.is_true(generated:find("border: 1px solid #cccccc !important;", 1, true) ~= nil)
        assert.is_true(generated:find("PAPA_KOREADER_TEXT_SCOPE_OVERRIDE_BEGIN", 1, true) ~= nil)
        assert.is_true(generated:find("blockquote *:not(#papa-koreader-text-scope-never-match),", 1, true) ~= nil)
        assert.is_true(generated:find("span.bracket-text *:not(#papa-koreader-text-scope-never-match)", 1, true) ~= nil)
        assert.is_true(generated:find("font-family: inherit !important;", 1, true) ~= nil)
        assert.is_true(generated:find("blockquote em, blockquote i,", 1, true) ~= nil)
        assert.is_true(generated:find("p.em {\n    font-style: italic !important;", 1, true) ~= nil)
        assert.is_nil(generated:find("em, i {\n    font-style:", 1, true))
        local restored = assert(generator.read(generated))
        assert.equals("Sarabun", restored.quotes["font-family"])
        assert.equals("1.2em", restored.quotes["font-size"])
    end)

    it("adds quote inheritance rules only when a Quotes context is configured", function()
        local generator = getGenerator()
        local body_only = assert(generator.build({
            body = { ["font-family"] = "Sarabun", ["font-size"] = "1em" },
        }))
        assert.is_nil(body_only:find(generator.TEXT_SCOPE_OVERRIDE_BEGIN, 1, true))

        local edited_body_only = assert(generator.applyChanges("p { color: red; }", {
            body = { ["font-size"] = "1.1em" },
        }))
        assert.is_nil(edited_body_only:find(generator.TEXT_SCOPE_OVERRIDE_BEGIN, 1, true))

        local stale_scope = "p { color: red; }\n\n" .. generator.textScopeOverride
        local cleaned_stale_scope = assert(generator.applyChanges(stale_scope, {
            body = { ["font-size"] = "1.1em" },
        }))
        assert.is_nil(cleaned_stale_scope:find(generator.TEXT_SCOPE_OVERRIDE_BEGIN, 1, true))

        local existing_scope = table.concat({
            "blockquote { font-family: Quote Font; }",
            "span.bracket-text { font-family: Quote Font; }",
        }, "\n") .. "\n\n" .. generator.textScopeOverride
        local edited_with_scope = assert(generator.applyChanges(existing_scope, {
            body = { ["font-size"] = "1.1em" },
        }))
        assert.is_true(edited_with_scope:find(generator.TEXT_SCOPE_OVERRIDE_BEGIN, 1, true) ~= nil)
    end)

    it("loads the Blockquote value before Bracket Text and legacy quote paragraph values", function()
        local generator = getGenerator()
        local parsed = generator.parse(table.concat({
            "blockquote p { font-family: Legacy Quote; font-size: 1.1em; }",
            "span.bracket-text { font-family: Bracket Font; font-size: 1.4em; background-color: #dddddd; }",
            "blockquote { font-family: Quote Font; background-color: #eeeeee; }",
        }, "\n"))
        assert.equals("Quote Font", parsed.quotes["font-family"])
        assert.equals("1.1em", parsed.quotes["font-size"])
        assert.equals("#eeeeee", parsed.blockquote_appearance["background-color"])
    end)

    it("preserves CSS variables and math expressions in Quotes", function()
        local generator = getGenerator()
        local edited = assert(generator.applyChanges(
            "blockquote { font-family: var(--quote-font); font-size: calc(1em + 2px); line-height: var(--quote-line-height); }",
            {
                quotes = {
                    ["font-family"] = "var(--quote-font)",
                    ["font-size"] = "calc(1em + 2px)",
                    ["line-height"] = "var(--quote-line-height)",
                },
            }
        ))
        assert.is_true(edited:find("font-family: var(--quote-font) !important;", 1, true) ~= nil)
        assert.is_true(edited:find("font-size: calc(1em + 2px) !important;", 1, true) ~= nil)
        assert.is_true(edited:find("line-height: var(--quote-line-height) !important;", 1, true) ~= nil)
    end)

    it("detects legacy quote declarations that still need synchronization", function()
        local generator = getGenerator()
        local divergent = table.concat({
            "blockquote { font-family: Quote Font; font-size: 1.1em; }",
            "span.bracket-text { font-family: Bracket Font; font-size: 1.4em; }",
        }, "\n")
        assert.is_true(generator.needsQuoteSync(divergent))

        local unified = "blockquote, span.bracket-text { font-family: Quote Font; font-size: 1.1em; }"
        assert.is_true(generator.needsQuoteSync(unified))
        assert.is_false(generator.needsQuoteSync(unified .. "\n" .. generator.textScopeOverride))

        local conflicting_child = table.concat({
            "blockquote { font-family: Quote Font; font-size: 1.1em; }",
            "span.bracket-text { font-family: Quote Font; font-size: 1.1em; }",
            "blockquote p { font-family: Other Font; font-size: 1.4em; }",
        }, "\n")
        assert.is_true(generator.needsQuoteSync(conflicting_child))
        assert.is_false(generator.needsQuoteSync(conflicting_child .. "\n" .. generator.textScopeOverride))
        assert.is_false(generator.needsQuoteSync("p { font-family: Sarabun; }"))
    end)

    it("synchronizes shared Quotes values to both selectors when editing legacy CSS", function()
        local generator = getGenerator()
        local legacy = table.concat({
            "blockquote { font-family: Old Quote !important; font-size: 1em; background-color: #eeeeee; }",
            "span.bracket-text { font-family: Old Bracket; font-size: 0.8em; background-color: #dddddd; box-shadow: 1px 1px 2px #ccc; }",
        }, "\n")
        local edited = assert(generator.applyChanges(legacy, {
            quotes = {
                ["font-family"] = "Sarabun",
                ["font-size"] = "1.25em",
                ["font-weight"] = false,
                ["line-height"] = false,
                ["text-indent"] = false,
                ["text-align"] = false,
                ["text-align-last"] = false,
                ["padding"] = false,
                ["margin"] = false,
                ["box-sizing"] = false,
                ["display"] = false,
                ["border"] = false,
                ["border-radius"] = false,
                ["border-width"] = false,
                ["border-style"] = false,
                ["border-color"] = false,
            },
        }))
        assert.is_true(edited:find('font-family: "Sarabun" !important;', 1, true) ~= nil)
        assert.is_true(edited:find("font-size: 1.25em !important;", 1, true) ~= nil)
        assert.is_true(edited:find("span.bracket-text", 1, true) ~= nil)
        assert.is_nil(edited:find("font-family: Old Bracket;", 1, true))
        assert.is_nil(edited:find("font-size: 0.8em;", 1, true))
    end)

    it("keeps Block Quotes layout controls separate from shared Bracketing typography", function()
        local generator = getGenerator()
        local original = table.concat({
            "blockquote { margin: 10px 5px 12px 6px; background-color: #eeeeee; padding: 1em; max-width: 90%; }",
            "span.bracket-text { display: inline; }",
        }, "\n")
        local parsed = generator.parse(original)

        assert.equals("10px", parsed.blockquote_spacing["margin-top"])
        assert.equals("12px", parsed.blockquote_spacing["margin-bottom"])
        assert.equals("#eeeeee", parsed.blockquote_appearance["background-color"])
        assert.equals("1em", parsed.blockquote_appearance["padding"])
        assert.equals("90%", parsed.blockquote_appearance["max-width"])
        assert.is_nil(parsed.quotes["background-color"])
        assert.is_nil(parsed.bracket_text["margin-left"])
        assert.is_nil(parsed.bracket_text["margin-right"])

        local updated, err = generator.applyChanges(original, {
            blockquote_spacing = {
                ["margin-top"] = "1.2em",
                ["margin-bottom"] = "1.4em",
            },
            blockquote_appearance = {
                ["background-color"] = "#f8f8f8",
                ["max-width"] = "80%",
            },
            quotes = {
                ["font-family"] = "Shared Quote Font",
                ["color"] = "#222222",
            },
        })
        assert.is_nil(err)
        assert.is_true(updated:find("margin-top: 1.2em !important;", 1, true) ~= nil)
        assert.is_true(updated:find("margin-bottom: 1.4em !important;", 1, true) ~= nil)
        assert.is_true(updated:find("background-color: #f8f8f8 !important;", 1, true) ~= nil)
        assert.is_true(updated:find("max-width: 80% !important;", 1, true) ~= nil)
        assert.is_true(updated:find("font-family: \"Shared Quote Font\" !important;", 1, true) ~= nil)
        assert.is_true(updated:find("color: #222222 !important;", 1, true) ~= nil)
        assert.is_true(updated:find("display: inline;", 1, true) ~= nil)
        local quote_rule = updated:match("blockquote {([^}]*)}")
        assert.is_not_nil(quote_rule)
        assert.is_nil(quote_rule:find("margin-left:", 1, true))
        assert.is_nil(quote_rule:find("margin-right:", 1, true))
    end)

    it("includes centering compatibility rules in created and edited stylesheets", function()
        local generator = getGenerator()
        local generated, build_err = generator.build({})
        assert.is_nil(build_err)
        assert.is_true(generated:find(generator.CENTERING_OVERRIDE_BEGIN, 1, true) ~= nil)
        assert.is_true(generated:find(".img-container", 1, true) ~= nil)
        assert.is_true(generated:find('p[align="center"]', 1, true) ~= nil)
        assert.is_true(generated:find("img, svg, image", 1, true) ~= nil)
        assert.is_table(generator.read(generated))

        local edited, edit_err = generator.applyChanges("p { color: red; }", {})
        assert.is_nil(edit_err)
        assert.is_true(edited:find(generator.CENTERING_OVERRIDE_BEGIN, 1, true) ~= nil)
        assert.is_true(edited:find("p { color: red; }", 1, true) ~= nil)

        local edited_again, repeat_err = generator.applyChanges(edited, {})
        assert.is_nil(repeat_err)
        local _, marker_count = edited_again:gsub("PAPA_KOREADER_CENTERING_OVERRIDE_BEGIN", "")
        assert.equals(1, marker_count)
    end)

    it("persists image display and sizing values without compatibility overrides masking them", function()
        local generator = getGenerator()
        local original = "img { display: block; max-width: 85%; height: auto; margin-left: auto; margin-right: auto; }"
        local edited, edit_err = generator.applyChanges(original, {
            images = {
                ["display"] = "inline",
                ["max-width"] = "70%",
                ["height"] = "40%",
                ["margin-left"] = "1em",
                ["margin-right"] = "2em",
            },
        })
        assert.is_nil(edit_err)

        -- Reopening Edit must recover the selected visible Images controls,
        -- not the generated compatibility defaults.
        local reopened = generator.parse(edited)
        assert.equals("inline", reopened.images["display"])
        assert.equals("70%", reopened.images["max-width"])
        assert.equals("40%", reopened.images["height"])
        assert.equals("1em", reopened.images["margin-left"])
        assert.equals("2em", reopened.images["margin-right"])

        -- The compatibility block supplies centering defaults; the separate
        -- editor-owned block comes after it and therefore wins the cascade.
        local override_start = edited:find(generator.CENTERING_OVERRIDE_BEGIN, 1, true)
        local override_end = edited:find(generator.CENTERING_OVERRIDE_END, override_start, true)
        local settings_start = edited:find(generator.IMAGE_SETTINGS_OVERRIDE_BEGIN, 1, true)
        local settings_end = edited:find(generator.IMAGE_SETTINGS_OVERRIDE_END, settings_start, true)
        assert.is_not_nil(override_start)
        assert.is_not_nil(override_end)
        assert.is_not_nil(settings_start)
        assert.is_not_nil(settings_end)
        assert.is_true(settings_start > override_end)
        local override = edited:sub(override_start, override_end + #generator.CENTERING_OVERRIDE_END - 1)
        assert.is_true(override:find("margin-left: auto !important;", 1, true) ~= nil)
        assert.is_true(override:find("margin-right: auto !important;", 1, true) ~= nil)
        local settings = edited:sub(settings_start, settings_end + #generator.IMAGE_SETTINGS_OVERRIDE_END - 1)
        assert.is_true(settings:find("display: inline !important;", 1, true) ~= nil)
        assert.is_true(settings:find("max-width: 70% !important;", 1, true) ~= nil)
        assert.is_true(settings:find("height: 40% !important;", 1, true) ~= nil)
        assert.is_true(settings:find("margin-left: 1em !important;", 1, true) ~= nil)
        assert.is_true(settings:find("margin-right: 2em !important;", 1, true) ~= nil)

        -- A second edit must start from the saved values, then persist the
        -- new values again. This catches regressions where reopening Edit
        -- silently restores the original/default values.
        local second_edit = assert(generator.applyChanges(edited, {
            images = {
                ["display"] = "inline-block",
                ["max-width"] = "60%",
                ["height"] = "35%",
                ["margin-left"] = "3em",
                ["margin-right"] = "4em",
            },
        }))
        local reopened_again = generator.parse(second_edit)
        assert.equals("inline-block", reopened_again.images["display"])
        assert.equals("60%", reopened_again.images["max-width"])
        assert.equals("35%", reopened_again.images["height"])
        assert.equals("3em", reopened_again.images["margin-left"])
        assert.equals("4em", reopened_again.images["margin-right"])

        local defaults = assert(generator.build({}))
        local default_start = defaults:find(generator.CENTERING_OVERRIDE_BEGIN, 1, true)
        local default_end = defaults:find(generator.CENTERING_OVERRIDE_END, default_start, true)
        local default_block = defaults:sub(default_start, default_end)
        assert.is_true(default_block:find("display: block !important;", 1, true) ~= nil)
        assert.is_true(default_block:find("margin-left: auto !important;", 1, true) ~= nil)
        assert.is_true(default_block:find("margin-right: auto !important;", 1, true) ~= nil)

        local _, marker_count = edited:gsub("PAPA_KOREADER_CENTERING_OVERRIDE_BEGIN", "")
        assert.equals(1, marker_count)
        local _, settings_marker_count = second_edit:gsub("PAPA_KOREADER_IMAGE_SETTINGS_OVERRIDE_BEGIN", "")
        assert.equals(1, settings_marker_count)

        -- Existing publisher margins must not defeat the default centering.
        -- Only a value explicitly changed in the editor is written after the
        -- compatibility block.
        local publisher_css = "img { display: block; margin-left: 0; margin-right: 0; }"
        local publisher_edit = assert(generator.applyChanges(publisher_css, {
            images = { ["display"] = "inline" },
        }))
        local publisher_reopened = generator.parse(publisher_edit)
        assert.equals("inline", publisher_reopened.images["display"])
        assert.is_nil(publisher_reopened.images["margin-left"])
        assert.is_nil(publisher_reopened.images["margin-right"])
        local publisher_override_start = publisher_edit:find(generator.CENTERING_OVERRIDE_BEGIN, 1, true)
        local publisher_override_end = publisher_edit:find(generator.CENTERING_OVERRIDE_END, publisher_override_start, true)
        local publisher_override = publisher_edit:sub(publisher_override_start, publisher_override_end)
        assert.is_true(publisher_override:find("margin-left: auto !important;", 1, true) ~= nil)
        assert.is_true(publisher_override:find("margin-right: auto !important;", 1, true) ~= nil)
    end)


    it("persists flex-center and other centered layout spacing after repeated edits", function()
        local generator = getGenerator()
        local original = table.concat({
            "div.flex-center { display: block; margin-top: 1em; margin-bottom: 1em; padding-top: 0.2em; padding-bottom: 0.2em; }",
            ".center-line { margin-top: 2em; margin-bottom: 2em; }",
            ".center { margin-top: 0.5em; margin-bottom: 0.5em; }",
            ".p_img { margin-top: 0.8em; margin-bottom: 0.8em; }",
        }, "\n")
        local unchanged_save = assert(generator.applyChanges(original, {}))
        local unchanged_reopened = generator.parse(unchanged_save)
        assert.equals("1em", unchanged_reopened.flex_center["margin-top"])
        assert.equals("1em", unchanged_reopened.flex_center["margin-bottom"])
        assert.equals("2em", unchanged_reopened.center_line["margin-top"])
        assert.equals("2em", unchanged_reopened.center_line["margin-bottom"])

        local edited = assert(generator.applyChanges(original, {
            images = {
                ["display"] = "inline-block",
                ["max-width"] = "72%",
                ["height"] = "45%",
                ["margin-left"] = "1em",
                ["margin-right"] = "2em",
            },
            flex_center = {
                ["margin-top"] = "3em", ["margin-bottom"] = "4em",
                ["padding-top"] = "0.7em", ["padding-bottom"] = "0.8em",
            },
            center_line = { ["margin-top"] = "5em", ["margin-bottom"] = "6em" },
            centered = { ["margin-top"] = "0.7em", ["margin-bottom"] = "0.9em" },
            image_containers = { ["margin-top"] = "1.1em", ["margin-bottom"] = "1.2em" },
        }))
        local reopened = generator.parse(edited)
        assert.equals("3em", reopened.flex_center["margin-top"])
        assert.equals("4em", reopened.flex_center["margin-bottom"])
        assert.equals("0.7em", reopened.flex_center["padding-top"])
        assert.equals("0.8em", reopened.flex_center["padding-bottom"])
        assert.equals("5em", reopened.center_line["margin-top"])
        assert.equals("6em", reopened.center_line["margin-bottom"])
        assert.equals("0.7em", reopened.centered["margin-top"])
        assert.equals("0.9em", reopened.centered["margin-bottom"])
        assert.equals("1.1em", reopened.image_containers["margin-top"])
        assert.equals("1.2em", reopened.image_containers["margin-bottom"])
        assert.equals("inline-block", reopened.images["display"])
        assert.equals("72%", reopened.images["max-width"])
        assert.equals("45%", reopened.images["height"])
        assert.equals("1em", reopened.images["margin-left"])
        assert.equals("2em", reopened.images["margin-right"])

        local second_edit = assert(generator.applyChanges(edited, {
            flex_center = { ["margin-top"] = "7em", ["margin-bottom"] = "8em" },
        }))
        local reopened_again = generator.parse(second_edit)
        assert.equals("7em", reopened_again.flex_center["margin-top"])
        assert.equals("8em", reopened_again.flex_center["margin-bottom"])
        assert.equals("inline-block", reopened_again.images["display"])
        assert.equals("72%", reopened_again.images["max-width"])
        assert.equals("45%", reopened_again.images["height"])
        assert.equals("1em", reopened_again.images["margin-left"])
        assert.equals("2em", reopened_again.images["margin-right"])
        local settings_start = second_edit:find(generator.IMAGE_SETTINGS_OVERRIDE_BEGIN, 1, true)
        local settings_end = second_edit:find(generator.IMAGE_SETTINGS_OVERRIDE_END, settings_start, true)
        local settings = second_edit:sub(settings_start, settings_end)
        assert.is_true(settings:find("div.flex-center", 1, true) ~= nil)
        assert.is_true(settings:find("margin-top: 7em !important;", 1, true) ~= nil)
        assert.is_true(settings:find("margin-bottom: 8em !important;", 1, true) ~= nil)
        assert.is_true(settings:find("padding-top: 0.7em !important;", 1, true) ~= nil)
        assert.is_true(settings:find("padding-bottom: 0.8em !important;", 1, true) ~= nil)
    end)

    it("migrates missing centered layout values from older partial settings blocks", function()
        local generator = getGenerator()
        local legacy = table.concat({
            "/* " .. generator.FORMAT_ID .. " v" .. generator.FORMAT_VERSION .. " */",
            "div.flex-center { margin-top: 2em; margin-bottom: 3em; }",
            ".center-line { margin-top: 4em; margin-bottom: 5em; }",
            generator.IMAGE_SETTINGS_OVERRIDE_BEGIN,
            "img { max-width: 75% !important; }",
            generator.IMAGE_SETTINGS_OVERRIDE_END,
        }, "\n")
        local edited = assert(generator.applyChanges(legacy, {
            body = { ["font-size"] = "1.1em" },
        }))
        local reopened = generator.parse(edited)
        assert.equals("75%", reopened.images["max-width"])
        assert.equals("2em", reopened.flex_center["margin-top"])
        assert.equals("3em", reopened.flex_center["margin-bottom"])
        assert.equals("4em", reopened.center_line["margin-top"])
        assert.equals("5em", reopened.center_line["margin-bottom"])
    end)

    it("applies the clean Block Quotes layout and first-line indentation template", function()
        local generator = getGenerator()
        local css = assert(generator.build({
            blockquote_appearance = {
                ["text-indent"] = "2em",
                ["text-align"] = "justify",
                ["padding"] = "0.25em",
                ["max-width"] = "90%",
            },
            blockquote_spacing = {
                ["margin-top"] = "0.2em",
                ["margin-bottom"] = "0.1em",
            },
            quotes = {
                ["font-family"] = "Sarabun",
                ["font-size"] = "1.1em",
                ["line-height"] = "1.5",
            },
        }))

        assert.is_true(css:find(generator.BLOCKQUOTE_LAYOUT_OVERRIDE_BEGIN, 1, true) ~= nil)
        assert.is_true(css:find("display: block !important;", 1, true) ~= nil)
        assert.is_true(css:find("max-width: 90% !important;", 1, true) ~= nil)
        assert.is_true(css:find("margin-top: 0.2em !important;", 1, true) ~= nil)
        assert.is_true(css:find("margin-bottom: 0.1em !important;", 1, true) ~= nil)
        assert.is_true(css:find("text-indent: 2em !important;", 1, true) ~= nil)
        assert.is_true(css:find("text-align: justify !important;", 1, true) ~= nil)
        assert.is_true(css:find("padding: 0 !important;", 1, true) ~= nil)
        assert.is_true(css:find("background: transparent !important;", 1, true) ~= nil)
        assert.is_true(css:find("font-family: inherit !important;", 1, true) ~= nil)
        assert.is_true(css:find("blockquote p:last-child", 1, true) ~= nil)

        local edited = assert(generator.applyChanges(css, {}))
        local _, marker_count = edited:gsub("PAPA_KO_READER_BLOCKQUOTE_LAYOUT_OVERRIDE_BEGIN", "")
        assert.equals(1, marker_count)
        assert.is_true(edited:find("text-indent: 2em !important;", 1, true) ~= nil)
    end)

    it("keeps p.strong and p.em together and exposes only two inline emphasis groups", function()
        local generator = getGenerator()
        local css = assert(generator.build({
            strong_em_paragraphs = {
                ["padding-left"] = "0.5em",
                ["padding-right"] = "0.5em",
                ["text-align"] = "justify",
                ["margin-top"] = "0.3em",
                ["margin-bottom"] = "0.4em",
            },
            inline_bold = { ["font-weight"] = "700" },
            inline_italic = { ["font-weight"] = "300" },
        }))
        assert.is_true(css:find("p.strong,\np.em {", 1, true) ~= nil)
        assert.is_true(css:find("padding-left: 0.5em !important;", 1, true) ~= nil)
        assert.is_true(css:find("padding-right: 0.5em !important;", 1, true) ~= nil)
        assert.is_true(css:find("margin-top: 0.3em !important;", 1, true) ~= nil)
        assert.is_true(css:find("margin-bottom: 0.4em !important;", 1, true) ~= nil)
        assert.is_true(css:find("strong,\nb {", 1, true) ~= nil)
        assert.is_true(css:find("em,\ni {", 1, true) ~= nil)
        assert.is_nil(generator.getGroup("inline_strong"))
        assert.is_nil(generator.getGroup("inline_b"))
        assert.is_nil(generator.getGroup("inline_em"))
        assert.is_nil(generator.getGroup("inline_i"))
    end)

    it("scans quoted attribute selectors without stalling when editing", function()
        local generator = getGenerator()
        local original = 'p[data-note="quoted text"] { color: red; }'
        local updated, edit_err = generator.applyChanges(original, {
            strong_em_paragraphs = { ["font-size"] = "1em" },
        })
        assert.is_nil(edit_err)
        assert.is_true(updated:find('p[data-note="quoted text"] {', 1, true) ~= nil)
        assert.is_true(updated:find("font-size: 1em !important;", 1, true) ~= nil)
    end)

    it("matches rule braces after quoted font-family values when editing bold styles", function()
        local generator = getGenerator()
        local original = 'strong { font-family: "FC Hype [Non-commercial use]"; font-weight: 400; }'
        local updated, edit_err = generator.applyChanges(original, {
            inline_bold = { ["font-weight"] = "700" },
        })
        assert.is_nil(edit_err)
        assert.is_true(updated:find('font-family: "FC Hype [Non-commercial use]";', 1, true) ~= nil)
        assert.is_true(updated:find("font-weight: 700 !important;", 1, true) ~= nil)
    end)

    it("keeps bracket text nested in p.em at the special paragraph's font size", function()
        local generator = getGenerator()
        local css = assert(generator.build({
            strong_em_paragraphs = { ["font-size"] = "1em" },
            quotes = { ["font-size"] = "2em" },
        }))
        assert.is_true(css:find("p.strong span.bracket-text, p.em span.bracket-text,", 1, true) ~= nil)
        assert.is_true(css:find("p.strong span.bracket-text *, p.em span.bracket-text * {", 1, true) ~= nil)
        assert.is_true(css:find("font-size: inherit !important;", 1, true) ~= nil)
        assert.is_true(css:find("p.em {", 1, true) ~= nil)
        assert.is_true(css:find("font-style: italic !important;", 1, true) ~= nil)
        assert.is_nil(css:find("p.strong {\n    font-style: italic", 1, true))
    end)


    it("covers the selectors used by the Rev.107 Normal CSS template", function()
        local generator = getGenerator()
        local required = {
            "h1.topic", "h1.sub-topic", "h2.topic", "h2.sub-topic", "h2.sub-topic .title",
            "body p:first-of-type", "blockquote p", ".bold", ".small", "small",
            ".center-line", ".center", "p.center", "div.center", "center", "div.flex-center",
            ".p_img", ".img-container", "img", ".chapter-img", ".endvol-img", ".endbook-img",
            ".volimg", "hr", "div.sequence", ".footnote-ref", ".footnotes",
            'section[epub|type~="footnotes"]', ".footnotes h2", ".footnotes ol",
            ".footnotes li", ".back-link",
        }
        local all_selectors = {}
        for _, group in ipairs(generator.groups) do
            for _, selector in ipairs(group.selectors) do
                all_selectors[selector] = true
            end
        end
        for _, selector in ipairs(required) do
            assert.is_true(all_selectors[selector], "Missing Normal CSS selector: " .. selector)
        end
    end)

    it("parses and round-trips Normal CSS selector groups including flex-center", function()
        local generator = getGenerator()
        local normal_css = table.concat({
            "h1.topic { font-size: 1.7em; }",
            "body p:first-of-type { text-indent: 0.5em; }",
            "blockquote p { text-indent: 2em; margin-top: 5pt; }",
            ".bold { font-weight: bold; }",
            ".center-line { width: 40px; }",
            "div.flex-center { text-align: center; text-indent: 0; }",
            ".p_img { width: 100%; }",
            "img { max-width: 100%; height: auto; }",
            "div.sequence { margin: 1em 0; }",
            ".footnote-ref { font-size: 0.7em; }",
            ".footnotes li { margin-bottom: 0.8em; }",
            ".back-link { white-space: nowrap; }",
        }, "\n")
        local parsed = generator.parse(normal_css)
        assert.equals("1.7em", parsed.topic_headings["font-size"])
        assert.equals("0.5em", parsed.first_paragraph["text-indent"])
        assert.equals("2em", parsed.quote_paragraphs["text-indent"])
        assert.equals("bold", parsed.bold_class["font-weight"])
        assert.equals("40px", parsed.center_line["width"])
        assert.equals("center", parsed.flex_center["text-align"])
        assert.equals("100%", parsed.image_containers.width)
        assert.equals("100%", parsed.images["max-width"])
        assert.equals("auto", parsed.images.height)
        assert.equals("1em 0", parsed.sequence_blocks.margin)
        assert.equals("0.7em", parsed.footnote_reference["font-size"])
        assert.equals("0.8em", parsed.footnotes_item["margin-bottom"])
        assert.equals("nowrap", parsed.back_link["white-space"])

        local generated = assert(generator.build({
            flex_center = { ["text-align"] = "center", ["text-indent"] = "0", width = "100%" },
            images = { ["max-width"] = "100%", height = "auto" },
        }))
        assert.is_true(generated:find("PAPA_KOREADER_CENTERING_OVERRIDE_BEGIN", 1, true) ~= nil)
        assert.is_true(generated:find("PAPA_KOREADER_IMAGE_SETTINGS_OVERRIDE_BEGIN", 1, true) ~= nil)
        local restored = assert(generator.read(generated))
        assert.equals("center", restored.flex_center["text-align"])
        assert.equals("100%", restored.images["max-width"])
        assert.equals("auto", restored.images.height)
    end)

    it("continues to read older generated stylesheets without the newly added selector groups", function()
        local generator = getGenerator()
        local css = assert(generator.build({ paragraph = { ["font-size"] = "1.2em" } }))
        for _, group in ipairs(generator.groups) do
            if group.optional then
                local label = "/* PAPA_GENERATOR_GROUP_LABEL:" .. group.id .. " */"
                local first = css:find(label, 1, true)
                local ending = css:find("/* END PAPA_GENERATOR_GROUP:" .. group.id .. " */", first or 1, true)
                if first and ending then
                    local after = css:find("\n\n", ending, true)
                    if after then css = css:sub(1, first - 1) .. css:sub(after + 2) end
                end
            end
        end
        local restored = assert(generator.read(css))
        assert.equals("1.2em", restored.paragraph["font-size"])
    end)

end)