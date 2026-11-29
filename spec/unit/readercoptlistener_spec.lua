describe("Alt Status Bar chapter title", function()
    local ReaderCoptListener

    setup(function()
        require("commonrequire")
        ReaderCoptListener = require("apps/reader/modules/readercoptlistener")
    end)

    it("uses the page number supplied by the page update, not a stale footer page", function()
        local requested_page
        local listener = setmetatable({
            chapter_title = 1,
            base_alt_title = "Book title",
            current_alt_title = "Book title",
            document = {
                configurable = { status_line = 0 },
                setAltDocumentProp = function(_, key, value)
                    assert.are.equal("title", key)
                    listener_title = value
                end,
            },
            view = { view_mode = "page", footer = { pageno = 3 } },
            ui = {
                toc = {
                    getTocTitleByPage = function(_, pageno)
                        requested_page = pageno
                        return "Chapter " .. pageno
                    end,
                },
            },
            updateHeader = function() end,
        }, { __index = ReaderCoptListener })

        local assigned_title
        listener.document.setAltDocumentProp = function(_, key, value)
            assert.are.equal("title", key)
            assigned_title = value
        end
        listener:updateChapterTitle(17)
        assert.are.equal(17, requested_page)
        assert.are.equal("Chapter 17", assigned_title)
        assert.are.equal("Chapter 17", listener.current_alt_title)
    end)

    it("restores the original book title when chapter mode is disabled", function()
        local assigned_title
        local listener = setmetatable({
            chapter_title = 0,
            base_alt_title = "Book title",
            current_alt_title = "Chapter 4",
            document = {
                configurable = { status_line = 0 },
                setAltDocumentProp = function(_, key, value)
                    assigned_title = value
                end,
            },
            view = { view_mode = "page", footer = { pageno = 4 } },
            ui = { toc = {} },
            updateHeader = function() end,
        }, { __index = ReaderCoptListener })

        listener:updateChapterTitle(4)
        assert.are.equal("Book title", assigned_title)
        assert.are.equal("Book title", listener.current_alt_title)
    end)
end)
