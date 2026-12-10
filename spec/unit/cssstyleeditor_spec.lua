describe("CSS style editor source-preserving patches", function()
    setup(function()
        require("commonrequire")
    end)

    local function getModules()
        return require("apps/reader/modules/cssstyleeditor"),
            require("apps/reader/modules/cssstyleeditorschema")
    end

    local function findGroup(schema, id)
        for _, group in ipairs(schema) do
            if group.id == id then
                return group
            end
        end
    end

    it("appends a managed block without rewriting existing CSS", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_strong")
        local original = "/* keep duplicate rules */\nstrong { color: red; }\nstrong { font-size: 1em; }\n"
        local updated, err = editor.updateGroup(original, group, {
            ["font-family"] = '"Noto Sans Thai"',
            ["font-weight"] = "400",
        })

        assert.is_nil(err)
        assert.is_true(updated:sub(1, #original) == original)
        assert.is_true(updated:find("/* keep duplicate rules */", 1, true) ~= nil)
        assert.is_true(updated:find("strong { color: red; }", 1, true) ~= nil)
        assert.is_true(updated:find("font-family: \"Noto Sans Thai\" !important;", 1, true) ~= nil)
    end)

    it("updates only its own marked block and preserves other CSS bytes", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_em")
        local original = "p { text-indent: 2em; }\n"
        local first = assert(editor.updateGroup(original, group, {
            ["font-family"] = '"FC Hype [Non-commercial use]"',
            ["font-weight"] = "300",
        }))
        local second = assert(editor.updateGroup(first, group, {
            ["font-family"] = '"Noto Sans Thai"',
            ["font-weight"] = "400",
        }))

        assert.is_true(second:find("p { text-indent: 2em; }", 1, true) == 1)
        assert.is_true(second:find('font-family: "Noto Sans Thai" !important;', 1, true) ~= nil)
        assert.is_nil(second:find('font-family: "FC Hype [Non-commercial use]" !important;', 1, true))
        assert.equals(1, select(2, second:gsub("BEGIN KOReader CSS Style Editor: inline_em", "")))
    end)

    it("does not let inline Em edits change inline Strong", function()
        local editor, schema = getModules()
        local strong = findGroup(schema, "inline_strong")
        local em = findGroup(schema, "inline_em")
        local css = assert(editor.updateGroup("", strong, {
            ["font-family"] = '"Noto Sans Thai"',
            ["font-weight"] = "400",
        }))
        css = assert(editor.updateGroup(css, em, {
            ["font-family"] = '"FC Hype [Non-commercial use]"',
            ["font-weight"] = "300",
        }))

        assert.is_true(css:find("inline_strong", 1, true) ~= nil)
        assert.is_true(css:find("inline_em", 1, true) ~= nil)
        assert.is_true(css:find('font-family: "Noto Sans Thai" !important;', 1, true) ~= nil)
        assert.is_true(css:find('font-family: "FC Hype [Non-commercial use]" !important;', 1, true) ~= nil)
    end)

    it("rejects malformed managed blocks without changing the stylesheet", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_em")
        local malformed = "before\n/* BEGIN KOReader CSS Style Editor: inline_em */\n"
        local updated, err = editor.updateGroup(malformed, group, {
            ["font-weight"] = "300",
        })

        assert.is_nil(updated)
        assert.is_not_nil(err)
    end)

    it("rejects unsupported properties and unsafe declaration values", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_em")
        local css, err = editor.updateGroup("", group, {
            ["font-style"] = "italic",
        })
        assert.is_nil(css)
        assert.is_not_nil(err)

        css, err = editor.updateGroup("", group, {
            ["font-weight"] = "300; color: red",
        })
        assert.is_nil(css)
        assert.is_not_nil(err)

        css, err = editor.updateGroup("", group, {
            ["font-weight"] = "300 /*",
        })
        assert.is_nil(css)
        assert.is_not_nil(err)
    end)


    it("reads back only declarations owned by the visual editor", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_em")
        local css = "em { color: blue; }\n"
        css = assert(editor.updateGroup(css, group, {
            ["font-family"] = '"FC Hype [Non-commercial use]"',
            ["font-weight"] = "300",
        }))
        local declarations = assert(editor.readGroup(css, group))
        assert.equals('"FC Hype [Non-commercial use]"', declarations["font-family"])
        assert.equals("300 !important", declarations["font-weight"])
    end)

    it("accepts font family names containing letters r and n", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_em")
        local css, err = editor.updateGroup("", group, {
            ["font-family"] = '"FC Hype [Non-commercial use]"',
            ["font-weight"] = "300",
        })
        assert.is_not_nil(css)
        assert.is_nil(err)
        assert.is_true(css:find('"FC Hype [Non-commercial use]" !important;', 1, true) ~= nil)
    end)

    it("starts an appended editor block on a new line", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_strong")
        local original = "strong { color: red; }"
        local css = assert(editor.updateGroup(original, group, {
            ["font-weight"] = "700",
        }))
        assert.is_true(css:find(original .. "\n/* BEGIN KOReader CSS Style Editor: inline_strong */", 1, true) == 1)
    end)

    it("rejects unitless non-zero paragraph indentation", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "paragraph")
        local css, err = editor.updateGroup("", group, {
            ["text-indent"] = "2",
        })
        assert.is_nil(css)
        assert.is_not_nil(err)

        css, err = editor.updateGroup("", group, {
            ["text-indent"] = "2em",
        })
        assert.is_not_nil(css)
        assert.is_nil(err)
    end)

    it("reads existing author rules and honors the last duplicate selector", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_em")
        local original = [[
/* preserve this comment */
em { font-family: "FC Hype [Non-commercial use]"; font-weight: 300; color: blue; }
strong { font-weight: 700; }
em { font-weight: 400 !important; }
]]
        local declarations = assert(editor.readGroup(original, group))
        assert.equals('"FC Hype [Non-commercial use]"', declarations["font-family"])
        assert.equals("400 !important", declarations["font-weight"])
        assert.is_nil(declarations.color)
        assert.is_true(original:find("/* preserve this comment */", 1, true) ~= nil)
    end)

    it("reads declarations with quoted semicolons and ignores unrelated rules", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_strong")
        local original = [[
strong { font-family: "Family; Name"; font-weight: 700; }
em { font-weight: 300; }
]]
        local declarations = assert(editor.readGroup(original, group))
        assert.equals('"Family; Name"', declarations["font-family"])
        assert.equals("700", declarations["font-weight"])
    end)

    it("preserves comment-like text inside quoted author values", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_strong")
        local original = [[
/* real comment */
strong { font-family: "Family /* literal */ Name"; font-weight: 700; }
]]
        local declarations = assert(editor.readGroup(original, group))
        assert.equals('"Family /* literal */ Name"', declarations["font-family"])
        assert.equals("700", declarations["font-weight"])
    end)

    it("removes only its own editor block when all values are cleared", function()
        local editor, schema = getModules()
        local group = findGroup(schema, "inline_strong")
        local original = "/* user CSS */\nbody { color: black; }\n"
        local updated = assert(editor.updateGroup(original, group, {
            ["font-weight"] = "700",
        }))
        local restored = assert(editor.updateGroup(updated, group, {}))
        assert.equals(original, restored)
    end)
end)
