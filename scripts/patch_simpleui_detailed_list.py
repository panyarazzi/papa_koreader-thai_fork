#!/usr/bin/env python3
"""Apply the Papa detailed-list layout patch to the pinned upstream Simple UI source."""

from pathlib import Path

path = Path("simpleui.koplugin/features/library/sui_book_rows.lua")
source = path.read_text(encoding="utf-8")

start_marker = "    -- Right column: progress over file info.\n"
end_marker = "    -- The cover slot stays the first child: the native description hint is\n"
start = source.find(start_marker)
end = source.find(end_marker, start + len(start_marker))
if start < 0 or end < 0:
    raise SystemExit("Expected upstream sui_book_rows.lua layout markers were not found; refusing to patch an unknown revision.")

replacement = r'''    -- Keep the original cover slot and its geometry. All remaining row width
    -- belongs to the text stack: title, bold author, then metadata/progress.
    local wleft, slot_w = nil, 0
    if opts.cover_slot then wleft, slot_w = opts.cover_slot(bookinfo, dimen) end

    local text_x = slot_w + pad
    local main_w = math.max(1, dimen.w - text_x - pad)
    local TextBoxWidget = require("ui/widget/textboxwidget")

    local pages = book_info.pages or bookinfo.pages
    local progress = not settings.hide_page_info and M.progressText(book_info, pages, settings)
    local authors = M.authorsLine(bookinfo.authors)
    local metadata_parts = {}

    if settings.series_mode and bookinfo.series then
        metadata_parts[#metadata_parts + 1] = M.seriesLine(bookinfo.series, bookinfo.series_index)
    end
    if progress and not settings.progress_bar then
        metadata_parts[#metadata_parts + 1] = progress
    end
    if not settings.hide_file_info and opts.fileinfo then
        metadata_parts[#metadata_parts + 1] = opts.fileinfo
    end
    local metadata_text = #metadata_parts > 0 and BD.auto(table.concat(metadata_parts, " · ")) or nil

    local function makeBox(text, size, height, bold)
        if not text then return nil end
        return TextBoxWidget:new{
            text                          = text,
            face                          = Font:getFace(SUIStyle.FACE_REGULAR, size),
            fgcolor                       = color,
            bold                          = bold or false,
            width                         = main_w,
            height                        = math.max(1, height),
            alignment                     = "left",
            height_adjust                 = true,
            height_overflow_show_ellipsis = true,
        }
    end

    local function naturalHeight(text, size, bold)
        if not text then return 0 end
        local probe = makeBox(text, size, dimen.h, bold)
        local height = probe:getSize().h
        probe:free()
        return math.min(dimen.h, math.max(textHeight(size), height))
    end

    local title_text = BD.auto(bookinfo.title or item.text or "")
    local author_text = authors and BD.auto(authors) or nil
    local title_min_h = textHeight(title_size)
    local info_h = textHeight(info_size)
    local author_natural_h = naturalHeight(author_text, info_size, true)
    local metadata_natural_h = naturalHeight(metadata_text, info_size, false)

    -- Keep the existing progress-bar setting. It now occupies the metadata
    -- section's full width instead of a separate far-right column.
    local progress_row
    local progress_bar_h = 0
    if settings.progress_bar and progress then
        local label = UI.makeColoredText{
            text      = M.barText(book_info, pages, settings),
            face      = Font:getFace(SUIStyle.FACE_REGULAR, info_size),
            fgcolor   = color,
            max_width = math.max(1, math.floor(main_w * 0.45)),
        }
        local label_w = math.min(label:getSize().w, math.floor(main_w * 0.45))
        local bar_w = math.max(1, main_w - pad - label_w)
        local bar
        if settings.progress_bar == "dots" then
            local big = math.max(2, math.floor(info_h * 0.4))
            local pitch = math.max(1, math.min(math.floor(big * 1.6),
                math.floor((bar_w - big) / (M.DOT_COUNT - 1))))
            bar_w = (M.DOT_COUNT - 1) * pitch + big
            bar = _dotsBar(bar_w, info_h, M.dotsFilled(M.barFraction(book_info), M.DOT_COUNT), big, pitch)
        else
            bar = UI.progressBar(bar_w, M.barFraction(book_info), math.max(2, math.floor(info_h / 3)))
        end
        progress_row = HorizontalGroup:new{
            align = "center",
            bar,
            HorizontalSpan:new{ width = pad },
            label,
        }
        progress_bar_h = math.max(info_h, progress_row:getSize().h)
    end

    local has_author = author_text ~= nil
    local has_metadata = metadata_text ~= nil or progress_row ~= nil
    local secondary_gaps = (has_author and 1 or 0) + (has_metadata and 1 or 0)
    local secondary_budget = math.max(0, dimen.h - title_min_h - secondary_gaps * gap)

    -- Preserve the author and at least one metadata line before allowing the
    -- title to use the remaining height. Long text is clipped with an
    -- ellipsis within its own allocated box; sections never overlap.
    local author_h = math.min(author_natural_h, math.max(0, math.floor(secondary_budget * 0.45)))
    if has_author then author_h = math.max(math.min(info_h, secondary_budget), author_h) end

    local metadata_h = math.min(metadata_natural_h + progress_bar_h
        + (metadata_text and progress_row and gap or 0),
        math.max(0, secondary_budget - author_h))
    if has_metadata and metadata_h < info_h and secondary_budget - author_h >= info_h then
        metadata_h = info_h
        if has_author and author_h > info_h then
            author_h = math.min(author_h, secondary_budget - metadata_h)
        end
    end

    local title_h = math.max(1, dimen.h
        - (has_author and (gap + author_h) or 0)
        - (has_metadata and (gap + metadata_h) or 0))
    local wtitle = makeBox(title_text, title_size, title_h, false)
    local wauthor = has_author and makeBox(author_text, info_size, author_h, true) or nil

    local wmetadata
    if has_metadata then
        wmetadata = VerticalGroup:new{ align = "left" }
        local bar_h = progress_row and math.min(progress_bar_h, metadata_h) or 0
        local text_h = metadata_text and math.max(1, metadata_h - bar_h
            - (progress_row and gap or 0)) or 0
        if metadata_text and text_h > 0 then
            wmetadata[#wmetadata + 1] = makeBox(metadata_text, info_size, text_h, false)
        end
        if progress_row and bar_h > 0 then
            if #wmetadata > 0 then
                wmetadata[#wmetadata + 1] = VerticalSpan:new{ width = gap }
            end
            wmetadata[#wmetadata + 1] = progress_row
        end
    end

    local wmain = VerticalGroup:new{ align = "left", wtitle }
    if wauthor then
        wmain[#wmain + 1] = VerticalSpan:new{ width = gap }
        wmain[#wmain + 1] = wauthor
    end
    if wmetadata then
        wmain[#wmain + 1] = VerticalSpan:new{ width = gap }
        wmain[#wmain + 1] = wmetadata
    end

'''
source = source[:start] + replacement + source[end:]

source = source.replace('    local RightContainer  = require("ui/widget/container/rightcontainer")\n', '')
old_tail = '''    if wright then
        row[#row + 1] = RightContainer:new{
            dimen = Geom:new{ w = dimen.w, h = dimen.h },
            wright,
        }
    end
'''
if old_tail not in source:
    raise SystemExit("Expected old right-column container was not found; refusing to produce a partial patch.")
source = source.replace(old_tail, "", 1)

if "wright" in source or "right_w" in source:
    raise SystemExit("Old right-column identifiers remain after patch.")
if "TextBoxWidget" not in source or "bold                          = bold or false" not in source:
    raise SystemExit("Patched layout validation failed.")

path.write_text(source, encoding="utf-8")
print("Patched Simple UI detailed book rows: full-width title, bold author, full-width metadata; cover slot unchanged.")
