describe("TextBoxWidget module", function()
    local TextBoxWidget, Font
    setup(function()
        require("commonrequire")
        Font = require("ui/font")
        TextBoxWidget = require("ui/widget/textboxwidget")
    end)

    it("should select the correct word on HoldWord event", function()
        local tw = TextBoxWidget:new{
            dimen = {x = 0, y = 0},
            face = Font:getFace("cfont", 25),
            text = 'YOOOOOOOOOOOOOOOO\nFoo.\nBar.\nFoo welcomes Bar into the fun.',
        }

        -- Pick a point inside the final character of "into" using the
        -- widget's own character-position geometry (works with XText userdata).
        local function getWordEndX(word)
            local byte_start = assert(tw.text:find(word, 1, true))
            -- This fixture is ASCII, so byte and character positions are identical.
            local char_idx = byte_start + #word - 2
            local x0, y0 = tw:_getXYForCharPos(char_idx)
            local x1, y1 = tw:_getXYForCharPos(char_idx + 1)
            assert.equals(y0, y1)
            return (x0 + x1) / 2
        end

        local end_x = getWordEndX("into")

        local pos={x=110,y=4}
        tw:onHoldStartText(nil, {pos=pos})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'YOOOOOOOOOOOOOOOO')
        end, {pos=pos})

        pos={x=0,y=50}
        tw:onHoldStartText(nil, {pos=pos})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'Foo')
        end, {pos=pos})

        pos={x=20,y=80}
        tw:onHoldStartText(nil, {pos=pos})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'Bar')
        end, {pos=pos})

        tw:onHoldStartText(nil, {pos={x=50, y=100}})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'welcomes Bar into')
        end, {pos={x=end_x, y=100}})

        tw:onHoldStartText(nil, {pos={x=20, y=80}})
        tw:onHoldReleaseText(function(w)
            assert.is.same(w, 'Bar.\nFoo welcomes Bar into')
        end, {pos={x=end_x, y=100}})