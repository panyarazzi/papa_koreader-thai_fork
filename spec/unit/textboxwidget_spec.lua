describe("TextBoxWidget module", function()
    local TextBoxWidget, Font
    setup(function()
        require("commonrequire")
        Font = require("ui/font")
        TextBoxWidget = require("ui/widget/textboxwidget")
    end)

    -- Build touch coordinates from the actual shaped glyph positions.
    -- Fixed pixel coordinates are font/platform dependent and can land in
    -- trailing whitespace on macOS while landing inside the word on Linux.
    local function pointForChar(tw, char_pos)
        local line_num, line
        for i, candidate in ipairs(tw.vertical_string_list) do
            if candidate.end_offset
                and char_pos >= candidate.offset
                and char_pos <= candidate.end_offset then
                line_num, line = i, candidate
                break
            end
        end
        assert(line, "Could not find line for character " .. char_pos)
        tw:_shapeLine(line)
        for _, glyph in ipairs(line.xglyphs or {}) do
            if glyph.is_cluster_start
                and char_pos >= glyph.text_index
                and char_pos < glyph.text_index + glyph.cluster_len then
                local char_offset = char_pos - glyph.text_index
                local char_width = glyph.w / glyph.cluster_len
                local x
                if glyph.is_rtl then
                    x = glyph.x1 - (char_offset + 0.5) * char_width
                else
                    x = glyph.x0 + (char_offset + 0.5) * char_width
                end
                local view_top_line = tw.height == nil and 1 or tw.virtual_line_num
                return {
                    x = x,
                    y = (line_num - view_top_line) * tw.line_height_px
                        + tw.line_height_px / 2,
                }
            end
        end
        error("Could not find glyph for character " .. char_pos)
    end

    local function pointForText(tw, needle, char_offset)
        local byte_pos = assert(tw.text:find(needle, 1, true), "Text not found: " .. needle)
        -- All target strings in this test are ASCII, so byte and character
        -- positions are identical.
        return pointForChar(tw, byte_pos + (char_offset or 0))
    end

    it("should select the correct word on HoldWord event", function()
        local tw = TextBoxWidget:new{
            dimen = {x = 0, y = 0},
            face = Font:getFace("cfont", 25),
            text = 'YOOOOOOOOOOOOOOOO\\nFoo.\\nBar.\\nFoo welcomes Bar into the fun.',
        }

        local pos = pointForText(tw, "YOOOOOOOOOOOOOOOO")
        tw:onHoldStartText(nil, {pos = pos})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'YOOOOOOOOOOOOOOOO')
        end, {pos = pos})

        pos = pointForText(tw, "Foo.")
        tw:onHoldStartText(nil, {pos = pos})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'Foo')
        end, {pos = pos})

        pos = pointForText(tw, "Bar.")
        tw:onHoldStartText(nil, {pos = pos})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'Bar')
        end, {pos = pos})

        local start_pos = pointForText(tw, "welcomes")
        local end_pos = pointForText(tw, "into", 3)
        tw:onHoldStartText(nil, {pos = start_pos})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'welcomes Bar into')
        end, {pos = end_pos})

        start_pos = pointForText(tw, "Bar.")
        end_pos = pointForText(tw, "into", 3)
        tw:onHoldStartText(nil, {pos = start_pos})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'Bar.\\nFoo welcomes Bar into')
        end, {pos = end_pos})

        --[[
        -- No more used, not implemented when use_xtext=true
        tw:onHoldWord(function(w)
            assert.is.same(w, 'YOOOOOOOOOOOOOOOO')
        end, {pos=pos})
        tw:onHoldWord(function(w)
            assert.is.same(w, 'Foo')
        end, {pos=pos})
        tw:onHoldWord(function(w)
            assert.is.same(w, 'Bar')
        end, {pos=pos})
        ]]--
    end)

    it("should build text cache correctly", function()
        local tw = TextBoxWidget:new{
            dimen = {x = 0, y = 0},
            face = Font:getFace("cfont", 25),
            text = 'Hello World',
        }

        tw:_buildTextCache()
        assert.is_not_nil(tw._text_cache)
        assert.is_not_nil(tw._text_cache.lower)
        assert.is_not_nil(tw._text_cache.chars)
        assert.is_not_nil(tw._text_cache.char_to_byte)
        assert.is_not_nil(tw._text_cache.byte_to_char)
    end)

    it("should find text in widget", function()
        local tw = TextBoxWidget:new{
            dimen = {x = 0, y = 0, w = 400, h = 600},
            face = Font:getFace("cfont", 25),
            text = 'The quick brown fox jumps over the lazy dog',
            virtual_line_num = 1,
            lines_per_page = 10,
        }

        tw.vertical_string_list = {{offset = 1}}
        local result = tw:findText('quick')
        assert.is_true(result)
        assert.is_not_nil(tw.highlight_start_idx)
        assert.is_not_nil(tw.highlight_end_idx)
    end)

    it("should return false when finding nonexistent text", function()
        local tw = TextBoxWidget:new{
            dimen = {x = 0, y = 0, w = 400, h = 600},
            face = Font:getFace("cfont", 25),
            text = 'The quick brown fox',
            virtual_line_num = 1,
        }

        tw.vertical_string_list = {{offset = 1}}
        local result = tw:findText('xyz')
        assert.is_false(result)
    end)

    it("should clear search results", function()
        local tw = TextBoxWidget:new{
            dimen = {x = 0, y = 0, w = 400, h = 600},
            face = Font:getFace("cfont", 25),
            text = 'search test text',
            virtual_line_num = 1,
        }

        tw.search_term = 'test'
        tw._search_lower = 'test'
        tw._search_char_len = 4
        tw._match_page_list = {1}
        tw._match_page_index = 1
        tw.highlight_start_idx = 1
        tw.highlight_end_idx = 4

        tw:clearSearch(false)
        assert.is_nil(tw.search_term)
        assert.is_nil(tw._search_lower)
        assert.is_nil(tw._search_char_len)
        assert.is_nil(tw._match_page_list)
        assert.is_nil(tw._match_page_index)
    end)

    it("should build match page list correctly", function()
        local tw = TextBoxWidget:new{
            dimen = {x = 0, y = 0, w = 400, h = 600},
            face = Font:getFace("cfont", 25),
            text = 'foo bar foo baz foo',
            virtual_line_num = 1,
        }

        tw:_buildTextCache()
        tw._search_lower = 'foo'
        tw.getCharPageTopLineNumber = function(self, char) return 1 end

        tw:_buildMatchPageList()
        assert.is_not_nil(tw._match_page_list)
    end)

    it("should navigate to next page with matches", function()
        local tw = TextBoxWidget:new{
            dimen = {x = 0, y = 0, w = 400, h = 600},
            face = Font:getFace("cfont", 25),
            text = 'foo bar foo baz foo',
            virtual_line_num = 1,
            lines_per_page = 5,
        }

        tw._match_page_list = {1, 3, 5}
        tw.vertical_string_list = {{offset = 1}, {offset = 10}, {offset = 20}}

        local result = tw:findTextNextPage(1)
        assert.is_true(result)
    end)
end)
