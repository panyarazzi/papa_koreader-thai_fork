describe("CSS style editor schema", function()
    setup(function()
        require("commonrequire")
    end)

    local function find_group(schema, id)
        for _, group in ipairs(schema) do
            if group.id == id then
                return group
            end
        end
    end

    local function has_selector(group, selector)
        for _, value in ipairs(group.selectors or {}) do
            if value == selector then
                return true
            end
        end
        return false
    end

    local function has_property(group, property)
        for _, value in ipairs(group.properties or {}) do
            if value == property then
                return true
            end
        end
        return false
    end

    it("keeps paragraph Strong and Em in one shared group", function()
        local schema = require("apps/reader/modules/cssstyleeditorschema")
        local group = find_group(schema, "strong_em_paragraphs")

        assert.is_not_nil(group)
        assert.is_true(has_selector(group, "p.strong"))
        assert.is_true(has_selector(group, "p.em"))
        assert.is_true(has_property(group, "font-family"))
        assert.is_true(has_property(group, "font-weight"))
    end)

    it("keeps inline Strong and Em in independent groups", function()
        local schema = require("apps/reader/modules/cssstyleeditorschema")
        local strong = find_group(schema, "inline_strong")
        local em = find_group(schema, "inline_em")

        assert.is_not_nil(strong)
        assert.is_not_nil(em)
        assert.is_true(has_selector(strong, "strong"))
        assert.is_true(has_selector(em, "em"))
        assert.is_false(has_selector(strong, "em"))
        assert.is_false(has_selector(em, "strong"))
    end)

    it("does not expose font-style as an Em editor property", function()
        local schema = require("apps/reader/modules/cssstyleeditorschema")
        local em = find_group(schema, "inline_em")
        local blockquote_em = find_group(schema, "blockquote_inline_em")

        assert.is_not_nil(em)
        assert.is_not_nil(blockquote_em)
        assert.is_false(has_property(em, "font-style"))
        assert.is_false(has_property(blockquote_em, "font-style"))
    end)

    it("keeps blockquote inline Strong and Em independent", function()
        local schema = require("apps/reader/modules/cssstyleeditorschema")
        local strong = find_group(schema, "blockquote_inline_strong")
        local em = find_group(schema, "blockquote_inline_em")

        assert.is_not_nil(strong)
        assert.is_not_nil(em)
        assert.is_true(has_selector(strong, "blockquote strong"))
        assert.is_true(has_selector(em, "blockquote em"))
    end)
end)
