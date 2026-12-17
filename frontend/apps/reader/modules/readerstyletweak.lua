local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local CssTweaks = require("ui/data/css_tweaks")
local DataStorage = require("datastorage")
local Device = require("device")
local Dispatcher = require("dispatcher")
local Event = require("ui/event")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local FocusManager = require("ui/widget/focusmanager")
local MovableContainer = require("ui/widget/container/movablecontainer")
local Notification = require("ui/widget/notification")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextViewer = require("ui/widget/textviewer")
local StyleDiagnostics = require("apps/reader/modules/stylediagnostics")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")
local _ = require("gettext")
local C_ = _.pgettext
local Screen = Device.screen
local T = require("ffi/util").template

-- Simple widget for showing tweak info
local TweakInfoWidget = FocusManager:extend{
    tweak = nil,
    is_global_default = nil,
    toggle_global_default_callback = function() end,
    modal = true,
    width = math.floor(Screen:getWidth() * 0.75),
}

function TweakInfoWidget:init()
    local tweak = self.tweak
    if Device:isTouchDevice() then
        self.ges_events.Tap = {
            GestureRange:new{
                ges = "tap",
                range = Geom:new{
                    x = 0, y = 0,
                    w = Screen:getWidth(),
                    h = Screen:getHeight(),
                }
            }
        }
    end
    self:registerKeyEvents()

    local content = VerticalGroup:new{
        TextBoxWidget:new{
            text = tweak.title,
            bold = true,
            face = Font:getFace("infofont"),
            width = self.width,
        },
        VerticalSpan:new{
            width = Size.padding.large,
        },
    }
    if tweak.description then
        table.insert(content,
            TextBoxWidget:new{
                text = tweak.description,
                face = Font:getFace("smallinfofont"),
                width = self.width,
            }
        )
        table.insert(content, VerticalSpan:new{
            width = Size.padding.large,
        })
    end

    -- This css TextBoxWidget may make the widget overflow screen with
    -- large css text. For now, we don't bother with the complicated
    -- setup of a scrollable ScrollTextWidget.
    local css = tweak.css
    if not css and tweak.css_path then
        css = ""
        local f = io.open(tweak.css_path, "r")
        if f then
            css = f:read("*all")
            f:close()
        end
    end
    self.css_text = util.trim(css)
    self.css_frame = FrameContainer:new{
        bordersize = Size.border.thin,
        padding = Size.padding.large,
        focusable = true,
        focus_border_size = Size.border.thick,
        focus_inner_border = true,
        TextBoxWidget:new{
            text = self.css_text,
            face = Font:getFace("infont", 16),
            width = self.width - 2*Size.padding.large,
            para_direction_rtl = false, -- LTR
        }
    }
    table.insert(content, self.css_frame)

    if self.is_global_default then
        table.insert(content, VerticalSpan:new{
            width = Size.padding.large,
        })
        table.insert(content,
            TextBoxWidget:new{
                text = _("This tweak is applied on all books."),
                face = Font:getFace("smallinfofont"),
                width = self.width,
            }
        )
    end

    content = FrameContainer:new{
        bordersize = 0,
        padding = Size.padding.large,
        padding_top = Size.padding.default,
        content,
    }

    local buttons = {
        {
            {
                text = self.is_tweak_in_dispatcher and _("Don't show in action list") or _("Show in action list"),
                callback = function()
                    self.toggle_tweak_in_dispatcher_callback()
                    UIManager:close(self)
                end,
            },
        },
        {
            {
                text = _("Close"),
                callback = function()
                    UIManager:close(self)
                end,
            },
            {
                text = self.is_global_default and _("Don't use on all books") or _("Use on all books"),
                callback = function()
                    self.toggle_global_default_callback()
                    UIManager:close(self)
                end,
            },
        },
    }

    local button_table = ButtonTable:new{
        width = content:getSize().w,
        buttons = buttons,
        zero_sep = true,
        show_parent = self,
    }

    -- Note: for devices with DPad but no clipboard, button_table is a FocusManager
    --       so the widget should work correctly nonetheless.
    if Device:hasDPad() and Device:hasClipboard() then
        self.css_frame.onPress = function()
            local item = self:getFocusItem()
            if item == self.css_frame then
                self:copyTextToClipboard(self.css_text)
                return true
            end
        end
        self.layout = {}
        table.insert(self.layout, 1, { self.css_frame })
        self:mergeLayoutInVertical(button_table)
        self:refocusWidget()
    end

    self.movable = MovableContainer:new{
        FrameContainer:new{
            background = Blitbuffer.COLOR_WHITE,
            radius = Size.radius.window,
            padding = Size.padding.default,
            padding_bottom = 0, -- no padding below buttontable
            VerticalGroup:new{
                align = "left",
                content,
                button_table,
            }
        }
    }
    self[1] = CenterContainer:new{
        dimen = Screen:getSize(),
        self.movable
    }
end

function TweakInfoWidget:registerKeyEvents()
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
end

TweakInfoWidget.onPhysicalKeyboardConnected = TweakInfoWidget.registerKeyEvents

function TweakInfoWidget:onShow()
    UIManager:setDirty(self, function()
        return "ui", self.movable.dimen
    end)
end

function TweakInfoWidget:onCloseWidget()
    UIManager:setDirty(nil, function()
        return "ui", self.movable.dimen
    end)
end

function TweakInfoWidget:onClose()
    UIManager:close(self)
    return true
end

function TweakInfoWidget:onTap(arg, ges)
    if ges.pos:intersectWith(self.css_frame.dimen) and Device:hasClipboard() then
        -- Tap inside CSS text copies it into clipboard (so it
        -- can be pasted into the book-specific tweak editor)
        self:copyTextToClipboard(self.css_text)
        return true
    elseif ges.pos:notIntersectWith(self.movable.dimen) then
        -- Tap outside closes widget
        self:onClose()
        return true
    end
    return false
end

function TweakInfoWidget:copyTextToClipboard(text)
    -- (Add \n on both sides for easier pasting)
    Device.input.setClipboardText("\n"..text.."\n")
    UIManager:show(Notification:new{
        text = _("CSS text copied to clipboard"),
    })
    return true
end

function TweakInfoWidget:onSelect()
    if self.selected.x == 1 then
        self:toggle_global_default_callback()
    end
    UIManager:close(self)
    return true
end

-- Ordering function for tweaks when appended to css_test.
-- The order needs to be consistent for crengine's stylesheet change
-- detection code to not invalidate cache across loadings.
local function tweakOrdering(l, r)
    if l.priority ~= r.priority then
        -- lower priority first in the CSS text
        return l.priority < r.priority
    end
    -- same priority: order by ids
    return l.id < r.id
end

-- Reader component for managing tweaks. The aggregated css_text
-- is actually requested from us and applied by ReaderTypeset
local ReaderStyleTweak = WidgetContainer:extend{
    tweaks_by_id = nil,
    tweaks_table = nil, -- sub-menu items
    nb_enabled_tweaks = 0, -- for use by main menu item
    css_text = nil, -- aggregated css text from tweaks individual css snippets
    enabled = true, -- allows for toggling between selected tweaks / none
    dispatcher_prefix_set = "style_tweak_set_",
    dispatcher_prefix_toggle = "style_tweak_",
}

function ReaderStyleTweak:isTweakEnabled(tweak_id)
    local g_enabled = false
    local enabled = false
    if self.global_tweaks[tweak_id] then
        enabled = true
        g_enabled = true
    end
    if self.doc_tweaks[tweak_id] == true then
        enabled = true
    elseif self.doc_tweaks[tweak_id] == false then
        enabled = false
    end
    return enabled, g_enabled
end

function ReaderStyleTweak:nbTweaksEnabled(sub_item_table)
    local nb_enabled = 0
    local nb_found = 0
    for _, item in ipairs(sub_item_table) do
        if item.sub_item_table then
            local sub_nb_enabled, sub_nb_found = self:nbTweaksEnabled(item.sub_item_table)
            nb_enabled = nb_enabled + sub_nb_enabled
            nb_found = nb_found + sub_nb_found
        elseif item.tweak_id then
            if self:isTweakEnabled(item.tweak_id) then
                nb_enabled = nb_enabled + 1
            end
            nb_found = nb_found + 1
        end
    end
    return nb_enabled, nb_found
end

function ReaderStyleTweak:resolveConflictsBeforeEnabling(id, conflicts_with)
    -- conflicts_with may be a string, an array or hash table of ids, or a function:
    -- make it a function for us here
    local conflicts_with_type = type(conflicts_with)
    local conflicts_with_func
    if conflicts_with_type == "function" then
        conflicts_with_func = conflicts_with
    elseif conflicts_with_type == "string" then
        conflicts_with_func = function(otid) return otid == conflicts_with end
    elseif conflicts_with_type == "table" then
        conflicts_with_func = function(otid) return conflicts_with[otid] ~= nil or util.arrayContains(conflicts_with, otid) end
    else
        conflicts_with_func = function(otid) return false end
    end
    local to_remove = {}
    for other_id, other_enabled in pairs(self.doc_tweaks) do
        -- We also reset the provided "id" for a complete cleanup,
        -- it is expected the caller will re-enable it
        if other_enabled and (other_id == id or conflicts_with_func(other_id)) then
            table.insert(to_remove, other_id)
        end
    end
    for _, other_id in ipairs(to_remove) do
        self.doc_tweaks[other_id] = nil
    end
    -- global_tweaks may also contain some conflicting ids: we need to make them false
    -- in doc_tweaks to have them disabled (but we keep them in global_tweaks)
    local to_make_false = {}
    for other_id, other_enabled in pairs(self.global_tweaks) do
        -- (We shouldn't be called if the provided "id" is already enabled
        -- in global_tweaks. So we don't check for that here.)
        if other_enabled and conflicts_with_func(other_id) then
            table.insert(to_make_false, other_id)
        end
    end
    for _, other_id in ipairs(to_make_false) do
        self.doc_tweaks[other_id] = false
    end
end

function ReaderStyleTweak:resolveConflictsBeforeMakingDefault(id, conflicts_with)
    local conflicts_with_type = type(conflicts_with)
    local conflicts_with_func
    if conflicts_with_type == "function" then
        conflicts_with_func = conflicts_with
    elseif conflicts_with_type == "string" then
        conflicts_with_func = function(otid) return otid == conflicts_with end
    elseif conflicts_with_type == "table" then
        conflicts_with_func = function(otid) return conflicts_with[otid] ~= nil or util.arrayContains(conflicts_with, otid) end
    else
        conflicts_with_func = function(otid) return false end
    end
    local to_remove = {}
    for other_id, other_enabled in pairs(self.global_tweaks) do
        -- We also reset the provided "id" for a complete cleanup,
        -- it is expected the caller will re-enable it
        if other_id == id or conflicts_with_func(other_id) then
            table.insert(to_remove, other_id)
        end
    end
    for _, other_id in ipairs(to_remove) do
        self.global_tweaks[other_id] = nil
    end
    -- Also remove the provided "id" and any conflicting one from doc_tweaks (where
    -- they may be false and prevent this new default to apply to current book)
    to_remove = {}
    for other_id, other_enabled in pairs(self.doc_tweaks) do
        if other_id == id or conflicts_with_func(other_id) then
            table.insert(to_remove, other_id)
        end
    end
    for _, other_id in ipairs(to_remove) do
        self.doc_tweaks[other_id] = nil
    end
end

-- Called by ReaderTypeset, returns the already built string
function ReaderStyleTweak:getCssText()
    return self.css_text
end

-- Build css_text, and request ReaderTypeset to apply it if wanted
function ReaderStyleTweak:updateCssText(apply)
    if self.enabled then
        local tweaks = {}
        for id, enabled in pairs(self.global_tweaks) do
            -- there are only enabled tweaks in global_tweaks, but we don't
            -- add them here if they appear in doc_tweaks (if enabled in
            -- doc_tweaks, they'll be added below; if disabled, they should
            -- not be added)
            if self.doc_tweaks[id] == nil then
                table.insert(tweaks, self.tweaks_by_id[id])
            end
        end
        for id, enabled in pairs(self.doc_tweaks) do
            -- there are enabled (true) and disabled (false) tweaks in doc_tweaks
            if self.doc_tweaks[id] == true then
                table.insert(tweaks, self.tweaks_by_id[id])
            end
        end
        table.sort(tweaks, tweakOrdering)
        self.nb_enabled_tweaks = 0
        local css_snippets = {}
        for _, tweak in ipairs(tweaks) do
            self.nb_enabled_tweaks = self.nb_enabled_tweaks + 1
            local css = tweak.css
            if not css and tweak.css_path then
                css = ""
                local f = io.open(tweak.css_path, "r")
                if f then
                    css = f:read("*all")
                    f:close()
                end
                -- We could store what's been read into tweak.css to avoid
                -- re-reading it, but this will allow a user to experiment
                -- without having to restart KOReader
            end
            css = util.trim(css)
            table.insert(css_snippets, css)
        end
        if self.book_style_tweak and self.book_style_tweak_enabled then
            self.nb_enabled_tweaks = self.nb_enabled_tweaks + 1
            table.insert(css_snippets, self.book_style_tweak)
        end
        self.css_text = table.concat(css_snippets, "\n")
        logger.dbg("made tweak css:\n".. self.css_text .. "[END]")
    else
        self.css_text = nil
        logger.dbg("made no tweak css (Style tweaks disabled)")
    end
    if apply then
        local apply_started = os.time()
        StyleDiagnostics.log("apply-stylesheet-event-begin")
        self.ui:handleEvent(Event:new("ApplyStyleSheet"))
        StyleDiagnostics.log("apply-stylesheet-event-end",
            "elapsed_seconds=" .. tostring(os.time() - apply_started))
    end
end

function ReaderStyleTweak:onReadSettings(config)
    self.enabled = config:nilOrTrue("style_tweaks_enabled")
    self.doc_tweaks = config:readSetting("style_tweaks") or {}
    -- Default globally enabled style tweaks (for new installations)
    -- are defined in css_tweaks.lua
    self.global_tweaks = G_reader_settings:readSetting("style_tweaks") or CssTweaks.DEFAULT_GLOBAL_STYLE_TWEAKS
    self.book_style_tweak = config:readSetting("book_style_tweak") -- string or nil
    self.book_style_tweak_enabled = config:readSetting("book_style_tweak_enabled")
    self.book_style_tweak_last_edit_pos = config:readSetting("book_style_tweak_last_edit_pos")
    self:updateCssText()
end

function ReaderStyleTweak:onSaveSettings()
    if self.enabled then
        self.ui.doc_settings:delSetting("style_tweaks_enabled")
    else
        self.ui.doc_settings:makeFalse("style_tweaks_enabled")
    end
    self.ui.doc_settings:saveSetting("style_tweaks", util.tableSize(self.doc_tweaks) > 0 and self.doc_tweaks or nil)
    G_reader_settings:saveSetting("style_tweaks", self.global_tweaks)
    G_reader_settings:saveSetting("style_tweaks_in_dispatcher", self.tweaks_in_dispatcher)
    self.ui.doc_settings:saveSetting("book_style_tweak", self.book_style_tweak)
    self.ui.doc_settings:saveSetting("book_style_tweak_enabled", self.book_style_tweak_enabled)
    self.ui.doc_settings:saveSetting("book_style_tweak_last_edit_pos", self.book_style_tweak_last_edit_pos)
end

local function dispatcherRegisterStyleTweak(tweak_id, tweak_title)
    Dispatcher:registerAction(ReaderStyleTweak.dispatcher_prefix_set..tweak_id,
        {category="string", event="ToggleStyleTweak", arg=tweak_id, title=T(_("Style tweak '%1'"), tweak_title), rolling=true,
            args={true, false}, toggle={_("on"), _("off")}})
    Dispatcher:registerAction(ReaderStyleTweak.dispatcher_prefix_toggle..tweak_id,
        {
            category="none",
            event="ToggleStyleTweak",
            arg=tweak_id,
            title=T(_("Style tweak '%1' toggle"), tweak_title),
            rolling=true,
            is_checked_func=function()
                local reader_ui = require("apps/reader/readerui").instance
                local style_tweak = reader_ui and reader_ui.styletweak
                if not style_tweak then return false end
                local enabled = style_tweak:isTweakEnabled(tweak_id)
                return enabled
            end,
        })
end

function ReaderStyleTweak:init()
    self.tweaks_in_dispatcher = G_reader_settings:readSetting("style_tweaks_in_dispatcher") or {}
    self.tweaks_by_id = {}
    self.tweaks_table = {}

    -- Add first item of sub-menu, that allows toggling between
    -- enabled tweaks / none (without the need to disable each of
    -- them)
    table.insert(self.tweaks_table, {
        text = _("Enable style tweaks (long-press for help)"),
        checked_func = function() return self.enabled end,
        callback = function()
            self.enabled = not self.enabled
            self:updateCssText(true) -- apply it immediately
        end,
        hold_callback = function()
            UIManager:show(InfoMessage:new{
                text = _([[
Style tweaks allow changing small parts of book styles (including the publisher/embedded styles) to make visual adjustments or disable unwanted publisher layout choices.

Some tweaks may be useful with some books, while resulting in undesirable effects with others.

You can enable individual tweaks on this book with a tap, or view more details about a tweak and enable it on all books with hold.]])
            })
        end,
        separator = true,
    })

    -- Single function for use as enabled_func
    local is_enabled = function() return self.enabled end

    -- Generic function to recursively build a sub_item_table (as expected
    -- by TouchMenu) from a table of tweak definitions (like CssTweaks from
    -- css_tweaks.lua, or like the one we build from user styletweaks
    -- directory files and sub-directories)
    local addTweakMenuItem
    addTweakMenuItem = function(menu, item, max_per_page)
        if type(item) == "table" and #item > 0 then -- sub-menu
            local sub_item_table = {}
            sub_item_table.max_per_page = max_per_page
            for _, it in ipairs(item) do
                addTweakMenuItem(sub_item_table, it, max_per_page) -- recurse
            end
            table.insert(menu, {
                text_func = function()
                    local text = item.title or "### undefined submenu title ###"
                    local nb_enabled, nb_found = self:nbTweaksEnabled(sub_item_table) -- luacheck: no unused
                    -- We could add nb_enabled/nb_found, but that makes for
                    -- a busy/ugly menu
                    -- text = string.format("%s (%d/%d)", text, nb_enabled, nb_found)
                    if nb_enabled > 0 then
                        text = string.format("%s (%d)", text, nb_enabled)
                    end
                    return text
                end,
                enabled_func = is_enabled,
                sub_item_table = sub_item_table,
                separator = item.separator,
            })
        elseif item.id then -- tweak menu item
            -- Set a default priority of 0 if item doesn't have one
            if not item.priority then item.priority = 0 end
            self.tweaks_by_id[item.id] = item
            table.insert(menu, {
                tweak_id = item.id,
                enabled_func = is_enabled,
                checked_func = function() return self:isTweakEnabled(item.id) end,
                text_func = function()
                    local title = item.title or "### undefined tweak title ###"
                    if self.tweaks_in_dispatcher[item.id] then
                        title = title .. "   \u{F144}"
                    end
                    return title
                end,
                text_star_func = function()
                    return self.global_tweaks[item.id]
                end,
                hold_callback = function(touchmenu_instance)
                    UIManager:show(TweakInfoWidget:new{
                        tweak = item,
                        is_global_default = self.global_tweaks[item.id],
                        toggle_global_default_callback = function()
                            if self.global_tweaks[item.id] then
                                self.global_tweaks[item.id] = nil
                                if self.doc_tweaks[item.id] == false then
                                    self.doc_tweaks[item.id] = nil
                                end
                            else
                                if item.conflicts_with and item.global_conflicts_with ~= false then
                                    -- For hold/makeDefault/global_tweaks, the tweak may provide 'global_conflicts_with':
                                    --   if 'false': no conflict checks
                                    --   if nil or 'true', use item.conflicts_with
                                    --   otherwise, use it instead of item.conflicts_with
                                    if item.global_conflicts_with ~= true and item.global_conflicts_with ~= nil then
                                        self:resolveConflictsBeforeMakingDefault(item.id, item.global_conflicts_with)
                                    else
                                        self:resolveConflictsBeforeMakingDefault(item.id, item.conflicts_with)
                                    end
                                    -- Remove all references in doc_tweak
                                    self:resolveConflictsBeforeEnabling(item.id, item.conflicts_with)
                                    self.doc_tweaks[item.id] = nil
                                end
                                self.global_tweaks[item.id] = true
                            end
                            touchmenu_instance:updateItems()
                            self:updateCssText(true) -- apply it immediately
                        end,
                        is_tweak_in_dispatcher = self.tweaks_in_dispatcher[item.id],
                        toggle_tweak_in_dispatcher_callback = function()
                            if self.tweaks_in_dispatcher[item.id] then
                                self.tweaks_in_dispatcher[item.id] = nil
                                Dispatcher:removeAction(self.dispatcher_prefix_toggle..item.id)
                                UIManager:broadcastEvent(Event:new("DispatcherActionNameChanged",
                                    { old_name = self.dispatcher_prefix_toggle..item.id, new_name = nil }))
                                Dispatcher:removeAction(self.dispatcher_prefix_set..item.id)
                                UIManager:broadcastEvent(Event:new("DispatcherActionNameChanged",
                                    { old_name = self.dispatcher_prefix_set..item.id, new_name = nil }))
                            else
                                self.tweaks_in_dispatcher[item.id] = item.title
                                dispatcherRegisterStyleTweak(item.id, item.title)
                            end
                            touchmenu_instance:updateItems()
                        end,
                    })
                end,
                callback = function()
                    -- enable/disable only for this book
                    self:onToggleStyleTweak(item.id, item, true) -- no notification
                end,
                separator = item.separator,
            })
        elseif item.info_text then -- informative menu item
            table.insert(menu, {
                text = item.title or "### undefined menu title ###",
                -- No check box.
                -- Show the info text when either tap or hold
                keep_menu_open = true,
                callback = function()
                    UIManager:show(InfoMessage:new{
                        text = item.info_text,
                    })
                end,
                hold_callback = function()
                    UIManager:show(InfoMessage:new{
                        text = item.info_text,
                    })
                end,
                separator = item.separator,
            })
        else
            table.insert(menu, {
                text = item.if_empty_menu_title or _("This section is empty"),
                enabled = false,
            })
        end
    end

    -- Add each of CssTweaks' top-level items as a sub-menu
    for _, item in ipairs(CssTweaks) do
        addTweakMenuItem(self.tweaks_table, item)
    end

    -- Users can put their own style tweaks as individual .css files into
    -- koreader/styletweaks/ directory. These can be organized into
    -- sub-directories that will show up as sub-menus.
    local user_styletweaks_dir = DataStorage:getDataDir() .. "/styletweaks"
    local user_tweaks_table = { title = _("User style tweaks") }

    -- Build a tweak definition table from the content of a directory
    local process_tweaks_dir
    process_tweaks_dir = function(dir, item_table, if_empty_menu_title)
        local file_list = {}
        local dir_list = {}
        if lfs.attributes(dir, "mode") == "directory" then
            for f in lfs.dir(dir) do
                if f ~= "." and f ~= ".."  then
                    local mode = lfs.attributes(dir.."/"..f, "mode")
                    if mode == "directory" then
                        table.insert(dir_list, f)
                    elseif mode == "file" and string.match(f, "%.css$") and not util.stringStartsWith(f, "._") then
                        table.insert(file_list, f)
                    end
                end
            end
        end
        table.sort(dir_list)
        table.sort(file_list)
        for __, subdir in ipairs(dir_list) do
            local sub_item_table = { title = subdir:gsub("_", " ") }
            process_tweaks_dir(dir.."/"..subdir, sub_item_table)
            table.insert(item_table, sub_item_table)
        end
        for __, file in ipairs(file_list) do
            local title = file:gsub("%.css$", ""):gsub("_", " ")
            local filepath = dir.."/"..file
            table.insert(item_table, {
                title = title,
                id = file, -- keep ".css" in id, to distinguish between koreader/user tweaks
                description = T(_("User style tweak at %1"), BD.filepath(filepath)),
                priority = 10, -- give user tweaks a higher priority
                css_path = filepath,
            })
        end
        if #item_table == 0 then
            table.insert(item_table, {
                if_empty_menu_title = if_empty_menu_title or _("No CSS tweak found in this directory"),
            })
        end
    end
    local if_empty_menu_title = _("Add your own tweaks in koreader/styletweaks/")
    process_tweaks_dir(user_styletweaks_dir, user_tweaks_table, if_empty_menu_title)
    self.tweaks_table[#self.tweaks_table].separator = true
    addTweakMenuItem(self.tweaks_table, user_tweaks_table, 6)
                                            -- limit to 6 user tweaks per page
    self.user_tweaks_menu_item = self.tweaks_table[#self.tweaks_table]
    self.user_tweaks_sub_item_table = self.user_tweaks_menu_item.sub_item_table
    -- Re-scan user CSS whenever this submenu is opened. The CSS Editor can
    -- create files after ReaderStyleTweak:init(), so the initial menu table
    -- may otherwise remain stale until the Reader is restarted.
    -- The menu widget reads sub_item_table directly; it does not support
    -- sub_item_table_func. Refresh the backing table after a successful save.

    -- Font-based generator for creating and editing user Style Tweaks.
    table.insert(self.tweaks_table, {
        text = _("CSS Style Editor"),
        callback = StyleDiagnostics.guard("open-css-style-editor", function()
            self:onShowCSSStyleEditor()
        end),
        separator = true,
    })

    -- Book-specific editable tweak
    self.tweaks_table[#self.tweaks_table].separator = true
    local book_tweak_item = {
        text_func = function()
            if self.book_style_tweak then
                return _("Book-specific tweak (long-press to edit)")
            else
                return _("Book-specific tweak")
            end
        end,
        enabled_func = function() return self.enabled end,
        checked_func = function() return self.book_style_tweak_enabled end,
        callback = function(touchmenu_instance)
            self:onToggleBookTweak(touchmenu_instance, true)
        end,
        hold_callback = function(touchmenu_instance)
            self:onEditBookTweak(touchmenu_instance)
        end,
    }
    table.insert(self.tweaks_table, book_tweak_item)

    self.ui.menu:registerToMainMenu(self)
    self:onDispatcherRegisterActions()
end

function ReaderStyleTweak:addToMainMenu(menu_items)
    -- insert table to main reader menu
    menu_items.style_tweaks = {
        text_func = function()
            if self.enabled and self.nb_enabled_tweaks > 0 then
                return T(_("Style tweaks (%1)"), self.nb_enabled_tweaks)
            else
                return _("Style tweaks")
            end
        end,
        sub_item_table = self.tweaks_table,
    }
end

function ReaderStyleTweak:onDispatcherRegisterActions()
    for tweak_id, tweak_title in pairs(self.tweaks_in_dispatcher) do
        dispatcherRegisterStyleTweak(tweak_id, tweak_title)
    end
end

function ReaderStyleTweak:onToggleStyleTweak(tweak_id, item, no_notification)
    local toggle
    if type(tweak_id) == "table" then -- Dispatcher action 'Style tweak set on/off'
        tweak_id, toggle = unpack(tweak_id)
    end
    if self.tweaks_by_id[tweak_id] == nil then return true end
    local enabled, g_enabled = self:isTweakEnabled(tweak_id)
    if enabled == toggle then return true end
    local text
    if enabled then
        if g_enabled then
            -- if globally enabled, mark it as disabled
            -- for this document only
            self.doc_tweaks[tweak_id] = false
        else
            self.doc_tweaks[tweak_id] = nil
        end
        text = T(C_("Style tweak", "Off: %1"), self.tweaks_in_dispatcher[tweak_id])
    else
        local conflicts_with
        if item then
            conflicts_with = item.conflicts_with
        else -- called from Dispatcher
            for _, v in ipairs(CssTweaks) do
                if v.id == tweak_id then
                    conflicts_with = v.conflicts_with
                    break
                end
            end
        end
        if conflicts_with then
            self:resolveConflictsBeforeEnabling(tweak_id, conflicts_with)
        end
        self.doc_tweaks[tweak_id] = true
        text = T(C_("Style tweak", "On: %1"), self.tweaks_in_dispatcher[tweak_id])
    end
    self:updateCssText(true) -- apply it immediately
    if not no_notification then
        Notification:notify(text)
    end
    return true
end

function ReaderStyleTweak:onToggleStyleTweaks(no_notification)
    self.enabled = not self.enabled
    self:updateCssText(true) -- apply it immediately
    if not no_notification then
        Notification:notify(self.enabled and _("Enabled style tweaks.") or _("Disabled style tweaks."))
    end
    return true
end


-- Collect user-authored CSS files recursively. The editor only operates
-- inside the writable user style-tweaks directory, never bundled CSS.
local function collectUserCssFiles(dir, files, relative)
    if lfs.attributes(dir, "mode") ~= "directory" then return end
    local dirs, names = {}, {}
    for name in lfs.dir(dir) do
        if name ~= "." and name ~= ".." and not util.stringStartsWith(name, "._") then
            local path = dir .. "/" .. name
            local mode = lfs.attributes(path, "mode")
            if mode == "directory" then
                table.insert(dirs, name)
            elseif mode == "file" and name:lower():match("%.css$") then
                table.insert(names, name)
            end
        end
    end
    table.sort(dirs)
    table.sort(names)
    for _, name in ipairs(names) do
        table.insert(files, {
            path = dir .. "/" .. name,
            title = (relative ~= "" and (relative .. "/") or "") .. name,
        })
    end
    for _, name in ipairs(dirs) do
        local child_relative = relative ~= "" and (relative .. "/" .. name) or name
        collectUserCssFiles(dir .. "/" .. name, files, child_relative)
    end
end

-- Refresh newly created root-level user stylesheets without restarting the Reader.
-- Existing tweak definitions and their enabled states are left untouched.
function ReaderStyleTweak:refreshUserStyleTweaks()
    local directory = DataStorage:getDataDir() .. "/styletweaks"
    local files = {}
    collectUserCssFiles(directory, files, "")
    local submenu = self.user_tweaks_sub_item_table
    if not submenu then return end

    local known = {}
    for id, tweak in pairs(self.tweaks_by_id) do
        if tweak.css_path and tweak.css_path:sub(1, #directory + 1) == directory .. "/" then
            known[id] = true
        end
    end

    for file_index, entry in ipairs(files) do
        -- Match the existing Style Tweaks convention: the CSS basename is
        -- the tweak ID, including for files in nested folders.
        local id = entry.title:match("([^/]+)$")
        if not known[id] then
                local item = {
                    title = id:sub(-4):lower() == ".css" and id:sub(1, -5):gsub("_", " ") or id:gsub("_", " "),
                    id = id,
                    description = _("User style tweak") .. ": " .. entry.path,
                    priority = 10,
                    css_path = entry.path,
                }
                self.tweaks_by_id[id] = item
                -- Remove the initial empty-directory placeholder, if present.
                for i = #submenu, 1, -1 do
                    if not submenu[i].tweak_id and not submenu[i].sub_item_table then
                        table.remove(submenu, i)
                    end
                end
                table.insert(submenu, {
                    tweak_id = id,
                    enabled_func = function() return self.enabled end,
                    checked_func = function() return self:isTweakEnabled(id) end,
                    text_func = function()
                        local title = item.title
                        if self.tweaks_in_dispatcher[id] then
                            title = title .. "   \u{F144}"
                        end
                        return title
                    end,
                    text_star_func = function() return self.global_tweaks[id] end,
                    hold_callback = function(touchmenu_instance)
                        UIManager:show(TweakInfoWidget:new{
                            tweak = item,
                            is_global_default = self.global_tweaks[id],
                            toggle_global_default_callback = function()
                                if self.global_tweaks[id] then
                                    self.global_tweaks[id] = nil
                                    if self.doc_tweaks[id] == false then
                                        self.doc_tweaks[id] = nil
                                    end
                                else
                                    if item.conflicts_with and item.global_conflicts_with ~= false then
                                        if item.global_conflicts_with ~= true and item.global_conflicts_with ~= nil then
                                            self:resolveConflictsBeforeMakingDefault(id, item.global_conflicts_with)
                                        else
                                            self:resolveConflictsBeforeMakingDefault(id, item.conflicts_with)
                                        end
                                        self:resolveConflictsBeforeEnabling(id, item.conflicts_with)
                                        self.doc_tweaks[id] = nil
                                    end
                                    self.global_tweaks[id] = true
                                end
                                touchmenu_instance:updateItems()
                                self:updateCssText(true)
                            end,
                            is_tweak_in_dispatcher = self.tweaks_in_dispatcher[id],
                            toggle_tweak_in_dispatcher_callback = function()
                                if self.tweaks_in_dispatcher[id] then
                                    self.tweaks_in_dispatcher[id] = nil
                                    Dispatcher:removeAction(self.dispatcher_prefix_toggle .. id)
                                    UIManager:broadcastEvent(Event:new("DispatcherActionNameChanged",
                                        { old_name = self.dispatcher_prefix_toggle .. id, new_name = nil }))
                                    Dispatcher:removeAction(self.dispatcher_prefix_set .. id)
                                    UIManager:broadcastEvent(Event:new("DispatcherActionNameChanged",
                                        { old_name = self.dispatcher_prefix_set .. id, new_name = nil }))
                                else
                                    self.tweaks_in_dispatcher[id] = item.title
                                    dispatcherRegisterStyleTweak(id, item.title)
                                end
                                touchmenu_instance:updateItems()
                            end,
                        })
                    end,
                    callback = function()
                        self:onToggleStyleTweak(id, item, true)
                    end,
                    separator = item.separator,
                })
        end
    end
    table.sort(submenu, function(a, b)
        -- Be defensive: stale menu rows or duplicate basenames must not
        -- dereference a missing tweak definition while opening this submenu.
        local a_tweak = a.tweak_id and self.tweaks_by_id[a.tweak_id]
        local b_tweak = b.tweak_id and self.tweaks_by_id[b.tweak_id]
        local at = a_tweak and a_tweak.title or (a.tweak_id and tostring(a.tweak_id) or "")
        local bt = b_tweak and b_tweak.title or (b.tweak_id and tostring(b.tweak_id) or "")
        if at == "" then return false end
        if bt == "" then return true end
        return at:lower() < bt:lower()
    end)
end

local function writeVerifiedTemporaryFile(path, content)
    local f, err = io.open(path, "w")
    if not f then return nil, err end
    local ok, write_err = f:write(content)
    if not ok then
        f:close()
        os.remove(path)
        return nil, write_err
    end
    local flushed, flush_err = f:flush()
    if not flushed then
        f:close()
        os.remove(path)
        return nil, flush_err
    end
    local closed, close_err = f:close()
    if not closed then
        os.remove(path)
        return nil, close_err
    end
    local verify = io.open(path, "r")
    if not verify then
        os.remove(path)
        return nil, _("Could not verify the temporary stylesheet.")
    end
    local written_content = verify:read("*all")
    verify:close()
    if written_content ~= content then
        os.remove(path)
        return nil, _("The temporary stylesheet did not match the source content.")
    end
    return true
end

local function writeUserCssSafely(path, content)
    local temp_path = path .. ".tmp"
    local ok, err = writeVerifiedTemporaryFile(temp_path, content)
    if not ok then return nil, err end

    if lfs.attributes(path, "mode") == "file" then
        local directory = path:match("^(.*)/[^/]+$") or "."
        local filename = path:match("([^/]+)$")
        local backup_directory = directory .. "/backup"
        if lfs.attributes(backup_directory, "mode") ~= "directory" then
            local made, mkdir_err = lfs.mkdir(backup_directory)
            if not made and lfs.attributes(backup_directory, "mode") ~= "directory" then
                os.remove(temp_path)
                return nil, mkdir_err or _("Could not create the stylesheet backup folder.")
            end
        end

        local backup_path = backup_directory .. "/" .. filename .. ".bak"
        local backup_mode = lfs.attributes(backup_path, "mode")
        if backup_mode == nil then
            -- Preserve the first/original CSS exactly once. Never replace an
            -- existing backup on later edits or when restoring the original.
            local source = io.open(path, "r")
            if not source then
                os.remove(temp_path)
                return nil, _("Could not read the original stylesheet for backup.")
            end
            local original_content = source:read("*all")
            source:close()
            local backup_temp = backup_path .. ".tmp"
            local backup_ok, backup_err = writeVerifiedTemporaryFile(backup_temp, original_content)
            if not backup_ok then
                os.remove(temp_path)
                return nil, backup_err
            end
            if lfs.attributes(backup_path, "mode") == nil then
                local saved, save_err = os.rename(backup_temp, backup_path)
                if not saved then
                    os.remove(backup_temp)
                    os.remove(temp_path)
                    return nil, save_err
                end
            else
                -- Another save already created the immutable original.
                os.remove(backup_temp)
            end
        elseif backup_mode ~= "file" then
            os.remove(temp_path)
            return nil, _("The stylesheet backup path exists but is not a file.")
        end
    end

    -- Replace the active CSS atomically; the original file is never moved
    -- away, and an existing .bak file is never touched.
    local moved, move_err = os.rename(temp_path, path)
    if not moved then
        os.remove(temp_path)
        return nil, move_err
    end
    return true
end
-- CSS editor entry point. Existing user stylesheets are edited as raw CSS;
-- arbitrary selectors, comments and declarations are never parsed or rebuilt.
function ReaderStyleTweak:onShowCSSStyleEditor()
    local dialog
    dialog = ButtonDialog:new{
        title = _("CSS Style Tweaks"),
        buttons = {
            {{
                text = _("Create Style Tweaks"),
                callback = StyleDiagnostics.guard("create-new-open", function()
                    UIManager:close(dialog)
                    self:onStartFontStyleCreate()
                end),
            }},
            {{
                text = _("Edit Style Tweaks"),
                callback = StyleDiagnostics.guard("edit-style-open", function()
                    UIManager:close(dialog)
                    self:onChooseGeneratedStyleToEdit()
                end),
            }},
            {{
                text = _("View diagnostics"),
                callback = function()
                    UIManager:close(dialog)
                    StyleDiagnostics.log("diagnostics-menu-opened")
                    local path = StyleDiagnostics.getLogPath()
                    if lfs.attributes(path, "mode") == "file" then
                        UIManager:show(TextViewer:new{ title = _("Rev.002 diagnostics"), file = path, text_type = "code" })
                    else
                        UIManager:show(InfoMessage:new{ text = _("No diagnostic events have been recorded yet.") })
                    end
                end,
            }},
            {{
                text = _("Prepare chat-sized log parts"),
                callback = function()
                    UIManager:close(dialog)
                    local parts, err = StyleDiagnostics.prepareChatParts(40, 5000)
                    if not parts then
                        UIManager:show(InfoMessage:new{ text = tostring(err) })
                    else
                        local folder = StyleDiagnostics.getLogPath():match("^(.*)/[^/]+$")
                        UIManager:show(InfoMessage:new{ text = T(_("Created %1 diagnostic part(s), each limited to 40 lines and about 5 KB. Folder: %2"), tostring(#parts), folder or StyleDiagnostics.getLogPath()) })
                    end
                end,
            }},
            {{
                text = _("Close"),
                callback = function() UIManager:close(dialog) end,
            }},
        },
        width = math.floor(Screen:getWidth() * 0.9),
        shrink_unneeded_width = true,
    }
    UIManager:show(dialog)
end

function ReaderStyleTweak:onStartFontStyleCreate()
    StyleDiagnostics.log("create-new-start")
    self.font_style_parameters = {}
    self.font_style_path = nil
    self.font_style_title = nil
    self.font_style_original_css = nil
    self.font_style_original_parameters = nil
    self:onShowFontStyleGroups()
end

-- List all readable CSS files, not only files carrying our generator header.
function ReaderStyleTweak:onChooseGeneratedStyleToEdit()
    local directory = DataStorage:getDataDir() .. "/styletweaks"
    local files = {}
    collectUserCssFiles(directory, files, "")
    local buttons = {}
    StyleDiagnostics.log("edit-style-scan", "directory=" .. directory .. "; css_files=" .. tostring(#files))
    for _, entry in ipairs(files) do
        local f = io.open(entry.path, "r")
        local css = f and (f:read("*all") or "") or nil
        if f then f:close() end
        StyleDiagnostics.log("edit-style-file", entry.path .. "; readable=" .. tostring(css ~= nil))
        if css ~= nil then
            local selected = entry
            table.insert(buttons, {{
                text = selected.title,
                align = "left",
                callback = StyleDiagnostics.guard("edit-select-file:" .. tostring(selected.title), function()
                    UIManager:close(self.font_style_file_dialog)
                    self:onSelectUserCssFile(selected.path, selected.title, css)
                end),
            }})
        end
    end
    if #buttons == 0 then
        table.insert(buttons, {{
            text = _("No readable CSS files found."),
            enabled = false,
        }})
    end
    table.insert(buttons, {{
        text = _("Back"),
        callback = function()
            UIManager:close(self.font_style_file_dialog)
            self:onShowCSSStyleEditor()
        end,
    }})
    self.font_style_file_dialog = ButtonDialog:new{
        title = _("Edit Style Tweaks — choose CSS file"),
        buttons = buttons,
        width = math.floor(Screen:getWidth() * 0.9),
        shrink_unneeded_width = true,
    }
    UIManager:show(self.font_style_file_dialog)
end

function ReaderStyleTweak:onSelectUserCssFile(path, title, original_css)
    local directory = path:match("^(.*)/[^/]+$") or "."
    local filename = path:match("([^/]+)$")
    local backup_path = directory .. "/backup/" .. filename .. ".bak"
    local has_backup = lfs.attributes(backup_path, "mode") == "file"
    local buttons = {{
        {
            text = _("Edit CSS"),
            callback = function()
                UIManager:close(self.font_style_file_action_dialog)
                self:onEditUserCssFile(path, title, original_css)
            end,
        },
    }}
    if has_backup then
        table.insert(buttons, {{
            text = _("Restore Original"),
            callback = function()
                UIManager:close(self.font_style_file_action_dialog)
                UIManager:show(ConfirmBox:new{
                    text = T(_("Restore the original CSS for %1? The current active stylesheet will be overwritten. The original backup will be kept unchanged."), title),
                    ok_callback = function()
                        self:onRestoreOriginalUserCss(path, title, backup_path)
                    end,
                })
            end,
        }})
    end
    table.insert(buttons, {{
        text = _("Cancel"),
        callback = function() UIManager:close(self.font_style_file_action_dialog) end,
    }})
    self.font_style_file_action_dialog = ButtonDialog:new{
        title = title,
        buttons = buttons,
        width = math.floor(Screen:getWidth() * 0.9),
        shrink_unneeded_width = true,
    }
    UIManager:show(self.font_style_file_action_dialog)
end

function ReaderStyleTweak:onRestoreOriginalUserCss(path, title, backup_path)
    local backup = io.open(backup_path, "r")
    if not backup then
        UIManager:show(InfoMessage:new{ text = _("The original CSS backup could not be read.") })
        return
    end
    local original_css = backup:read("*all")
    backup:close()
    local ok, err = writeUserCssSafely(path, original_css)
    if not ok then
        StyleDiagnostics.log("restore-original-failed", tostring(err))
        UIManager:show(InfoMessage:new{ text = T(_("Could not restore the original stylesheet: %1"), tostring(err)) })
        return
    end

    local refresh_started = os.time()
    StyleDiagnostics.log("save-refresh-begin")
    local refresh_ok, refresh_err = pcall(function() self:refreshUserStyleTweaks() end)
    StyleDiagnostics.log("save-refresh-duration",
        "elapsed_seconds=" .. tostring(os.time() - refresh_started))
    if not refresh_ok then
        StyleDiagnostics.log("restore-refresh-failed", tostring(refresh_err))
        UIManager:show(InfoMessage:new{ text = T(_("Original CSS was restored, but the Style Tweaks list could not refresh: %1"), tostring(refresh_err)) })
        return
    end
    local tweak_id = path:match("([^/]+)$")
    local tweak = self.tweaks_by_id and self.tweaks_by_id[tweak_id]
    if tweak then
        self.enabled = true
        self.doc_tweaks = self.doc_tweaks or {}
        self.doc_tweaks[tweak_id] = true
        tweak.css = nil
        local apply_started = os.time()
    StyleDiagnostics.log("save-apply-begin")
    local apply_ok, apply_err = pcall(function() self:updateCssText(true) end)
    StyleDiagnostics.log("save-apply-duration",
        "elapsed_seconds=" .. tostring(os.time() - apply_started))
        if not apply_ok then
            StyleDiagnostics.log("restore-apply-failed", tostring(apply_err))
            UIManager:show(InfoMessage:new{ text = T(_("Original CSS was restored, but could not be applied: %1"), tostring(apply_err)) })
            return
        end
    end
    StyleDiagnostics.log("restore-original-ok", tostring(path))
    UIManager:show(Notification:new{ text = T(_("Original CSS restored: %1"), title) })
end

function ReaderStyleTweak:onEditUserCssFile(path, title, original_css)
    local Generator = require("apps/reader/modules/cssstylegenerator")
    original_css = original_css or ""
    local parse_css = original_css
    local begin_marker = "/* PAPA_KOREADER_EDITOR_OVERRIDE_BEGIN */"
    local end_marker = "/* PAPA_KOREADER_EDITOR_OVERRIDE_END */"
    local first = parse_css:find(begin_marker, 1, true)
    local last = parse_css:find(end_marker, 1, true)
    if first and last and last > first then
        parse_css = parse_css:sub(1, first - 1) .. parse_css:sub(last + #end_marker)
    end
    StyleDiagnostics.log("edit-style-load", tostring(title) .. "; bytes=" .. tostring(#original_css))
    self.font_style_parameters = Generator.parse(parse_css)
    self.font_style_original_parameters = Generator.parse(parse_css)
    self.font_style_original_css = original_css
    self.font_style_path = path
    self.font_style_title = T(_("Edit Style Tweaks: %1"), title)
    self:onShowFontStyleGroups()
end

function ReaderStyleTweak:onShowFontStyleGroups()
    local Generator = require("apps/reader/modules/cssstylegenerator")
    local buttons = {}
    local group_labels = {
        body = "เนื้อหาทั่วไป", headings = "หัวข้อ H1–H6", topic_headings = "หัวข้อแบบ Banner และหัวข้อย่อย",
        paragraph = "ย่อหน้าทั่วไป", first_paragraph = "ย่อหน้าแรกของบท",
        quote_paragraphs = "ย่อหน้าภายในกรอบคำพูด", bold_class = "ข้อความที่กำหนดเป็นตัวหนา",
        small_text = "ข้อความขนาดเล็ก", center_line = "ข้อความสั้นกึ่งกลางหน้า",
        image_containers = "ตำแหน่งและระยะรอบรูปภาพ", chapter_banner = "แบนเนอร์ใต้ชื่อบท",
        ending_images = "แบนเนอร์ท้ายเล่ม / ท้ายตอน", volume_cover = "ภาพปกประจำเล่ม",
        sequence_blocks = "กลุ่มข้อความหรือลำดับเหตุการณ์",
        footnote_reference = "ตัวเลขอ้างอิงเชิงอรรถ", footnotes_container = "พื้นที่แสดงเชิงอรรถ",
        footnotes_heading = "หัวข้อเชิงอรรถ", footnotes_list = "ระยะเยื้องรายการเชิงอรรถ",
        footnotes_item = "ระยะห่างของเชิงอรรถแต่ละรายการ", back_link = "ลิงก์ย้อนกลับจากเชิงอรรถ",
        strong_em_paragraphs = "ย่อหน้าทั้งย่อหน้าที่เป็นตัวหนา / ตัวเอียง",
        inline_bold = "ตัวหนาภายในย่อหน้า", inline_italic = "ตัวเอียงภายในย่อหน้า",
        chapter_titles = "ชื่อบท", chapter_numbers = "เลขบทและป้ายกำกับบท",
        centered = "ข้อความและย่อหน้าที่จัดกึ่งกลาง", images = "ขนาดและการจัดวางรูปภาพ",
        flex_center = "เส้น | ใต้แบนเนอร์", chapter_separators = "เส้นคั่นบทและคั่นฉาก",
        separator_images = "รูปภาพที่ใช้คั่นบท / คั่นฉาก",
        quotes = "รูปแบบตัวอักษรในคำพูดและวงเล็บ",
    }
    local categories = {
        { title = "เนื้อหาและตัวอักษร", ids = { "body" } },
        { title = "หัวข้อและชื่อบท", ids = { "headings", "topic_headings", "chapter_titles", "chapter_numbers" } },
        { title = "ย่อหน้าและการจัดวางข้อความ", ids = { "paragraph", "first_paragraph", "sequence_blocks", "centered", "center_line" } },
        { title = "ข้อความตัวหนาและตัวเอียง", ids = { "strong_em_paragraphs", "inline_bold", "inline_italic", "bold_class", "small_text" } },
        { title = "คำพูดและข้อความในวงเล็บ", ids = { "quotes", "quote_paragraphs" } },
        { title = "รูปภาพและเส้นคั่น", ids = { "images", "image_containers", "chapter_banner", "ending_images", "volume_cover", "flex_center", "chapter_separators", "separator_images" } },
        { title = "เชิงอรรถและลิงก์อ้างอิง", ids = { "footnote_reference", "footnotes_container", "footnotes_heading", "footnotes_list", "footnotes_item", "back_link" } },
    }
    local groups_by_id = {}
    for _, group in ipairs(Generator.groups) do
        if not group.hidden then groups_by_id[group.id] = group end
    end
    StyleDiagnostics.log("create-selector-groups", "count=" .. tostring(#Generator.groups))
    for _, category in ipairs(categories) do
        local has_items = false
        for _, id in ipairs(category.ids) do
            if groups_by_id[id] then has_items = true end
        end
        if has_items then
            table.insert(buttons, {{ text = "── " .. category.title .. " ──", enabled = false }})
            for _, id in ipairs(category.ids) do
                local selected = groups_by_id[id]
                if selected then
                    table.insert(buttons, {{
                        text = group_labels[id] or selected.title,
                        align = "left",
                        callback = StyleDiagnostics.guard("create-select-group:" .. tostring(selected.id), function()
                            UIManager:close(self.font_style_group_dialog)
                            self:onEditFontStyleGroup(selected)
                        end),
                    }})
                end
            end
        end
    end
    if self.font_style_path then
        table.insert(buttons, {{
            text = _("Save as New CSS"),
            callback = StyleDiagnostics.guard("save-style-tweaks-as-new", function()
                UIManager:close(self.font_style_group_dialog)
                self:onPromptSaveAsNewCss()
            end),
        }})
    end
    table.insert(buttons, {{
        text = self.font_style_path and _("Save changes") or _("Generate stylesheet"),
        callback = StyleDiagnostics.guard("save-style-tweaks", function()
            UIManager:close(self.font_style_group_dialog)
            local save_ok, save_err = pcall(function() self:onSaveGeneratedFontStyle() end)
            if not save_ok then
                StyleDiagnostics.log("save-unhandled-error", tostring(save_err))
                UIManager:show(InfoMessage:new{
                    text = T(_("Style Tweaks could not be saved: %1"), tostring(save_err)),
                })
            end
        end),
    }})
    table.insert(buttons, {{
        text = _("Cancel"),
        callback = function()
            UIManager:close(self.font_style_group_dialog)
            self.font_style_parameters = nil
            self.font_style_path = nil
            self.font_style_original_css = nil
            self.font_style_original_parameters = nil
        end,
    }})
    self.font_style_group_dialog = ButtonDialog:new{
        title = self.font_style_title or "เลือกส่วนของหน้าหนังสือที่ต้องการปรับ",
        buttons = buttons,
        width = math.floor(Screen:getWidth() * 0.9),
        shrink_unneeded_width = true,
    }
    UIManager:show(self.font_style_group_dialog)
end

function ReaderStyleTweak:onEditFontStyleGroup(group)
    StyleDiagnostics.log("create-open-group", tostring(group and group.id))
    local translate = _
    local property_titles = {
        ["font-family"] = "แบบอักษร", ["font-weight"] = "ความหนาตัวอักษร",
        ["font-style"] = "ลักษณะตัวอักษร", ["font-size"] = "ขนาดตัวอักษร",
        ["letter-spacing"] = "ระยะห่างระหว่างตัวอักษร", ["line-height"] = "ระยะห่างระหว่างบรรทัด",
        ["color"] = "สีตัวอักษร", ["text-indent"] = "ระยะเยื้องบรรทัดแรก",
        ["margin-top"] = "ระยะห่างด้านบน", ["margin-bottom"] = "ระยะห่างด้านล่าง",
        ["margin"] = "ระยะห่างรอบนอก", ["padding"] = "พื้นที่ขอบด้านใน",
        ["padding-left"] = "พื้นที่ขอบด้านซ้าย", ["padding-right"] = "พื้นที่ขอบด้านขวา",
        ["text-align"] = "การจัดแนวข้อความ", ["text-align-last"] = "การจัดแนวบรรทัดสุดท้าย",
        ["word-break"] = "การตัดคำเมื่อขึ้นบรรทัดใหม่", ["hyphens"] = "การแบ่งคำด้วยยัติภังค์",
        ["background-color"] = "สีพื้นหลัง", ["box-sizing"] = "วิธีคำนวณขนาดกรอบ",
        ["display"] = "รูปแบบการแสดงผล", ["max-width"] = "ความกว้างสูงสุด",
        ["max-height"] = "ความสูงสูงสุด", ["width"] = "ความกว้าง", ["height"] = "ความสูง",
        ["margin-left"] = "ระยะห่างด้านซ้าย", ["margin-right"] = "ระยะห่างด้านขวา",
        ["padding-top"] = "พื้นที่ขอบด้านบน", ["padding-bottom"] = "พื้นที่ขอบด้านล่าง",
        ["vertical-align"] = "ตำแหน่งแนวตั้ง", ["text-decoration"] = "เส้นตกแต่งข้อความ",
        ["white-space"] = "การจัดการช่องว่าง", ["object-fit"] = "วิธีปรับภาพให้พอดีกรอบ",
        ["border-top"] = "เส้นขอบด้านบน", ["border-bottom"] = "เส้นขอบด้านล่าง",
        ["border-left"] = "เส้นขอบด้านซ้าย", ["border-right"] = "เส้นขอบด้านขวา",
        ["box-shadow"] = "เงาของกรอบ", ["border"] = "เส้นขอบ",
        ["border-radius"] = "ความโค้งของมุมกรอบ", ["border-width"] = "ความหนาเส้นขอบ",
        ["border-style"] = "รูปแบบเส้นขอบ", ["border-color"] = "สีเส้นขอบ",
    }
    local current = self.font_style_parameters[group.id] or {}
    local buttons = {}
    local group_help = {
        headings = "ใช้กับหัวข้อ H1–H6 ทั่วไป กำหนดระยะก่อนหัวข้อด้วย Margin Top และระยะหลังหัวข้อด้วย Margin Bottom ได้แยกกัน หากเป็นหัวข้อแบบ h1.topic, h1.sub-topic หรือ h2.topic ให้ใช้กลุ่มหัวข้อแบบ Banner และหัวข้อย่อย ซึ่งแยกการตั้งค่าไว้ต่างหาก",
        paragraph = "ใช้กำหนดรูปแบบและระยะห่างของย่อหน้าธรรมดา ค่า Space Before จะใช้กับย่อหน้าทั่วไป และเมื่อย่อหน้าอยู่ถัดจาก Block Quotes โดยตรง ระบบจะแสดงระยะนี้ด้วย padding-top เพื่อป้องกันการยุบรวมของ margin จนระยะที่ตั้งไว้ไม่ปรากฏ ส่วน Space After ใช้กับย่อหน้าก่อนองค์ประกอบถัดไป การตั้งค่านี้ไม่เปลี่ยนระยะห่างภายในกรอบ Block Quotes",
        centered = "ใช้กับ .center, p.center, div.center และแท็ก center สำหรับข้อความหรือย่อหน้าที่จัดกึ่งกลาง ปรับระยะก่อนและหลังได้ด้วย Margin Top / Margin Bottom โดยไม่เปลี่ยนการตั้งค่าของรูปภาพ",
        center_line = "ใช้กับ .center-line ซึ่งเป็นข้อความหรือสัญลักษณ์สั้นกึ่งกลางหน้า ปรับ Margin Top และ Margin Bottom แยกกันได้ ค่า margin แบบเดิมใน CSS จะถูกอ่านแยกเป็นด้านบนและด้านล่างให้ด้วย",
        flex_center = "ใช้กับเส้น | ใต้แบนเนอร์ ซึ่งใช้โครงสร้าง div.flex-center ครอบ strong ที่บรรจุเครื่องหมาย | ให้ปรับพื้นที่ว่างก่อนเส้นด้วย Padding Top และหลังเส้นด้วย Padding Bottom เพื่อเพิ่มพื้นที่ภายในกรอบโดยไม่เกิดปัญหา margin ยุบรวม ไม่เปลี่ยนรูปแบบ strong ในข้อความทั่วไป",
        chapter_banner = "ใช้กับรูปภาพแบนเนอร์ใต้ชื่อบท (.chapter-img) ปรับระยะด้านบนและด้านล่างของตัวแบนเนอร์ได้โดยตรง ส่วนระยะของกรอบรูปภาพโดยรอบยังปรับแยกได้ใน Image Containers",
        chapter_separators = "ใช้กับ hr และเส้นคั่นบทหรือคั่นฉาก ปรับระยะก่อน–หลังด้วย Margin Top / Margin Bottom และพื้นที่ภายในด้วย Padding Top / Padding Bottom ได้แยกกัน",
        strong_em_paragraphs = "กลุ่มนี้ใช้กับย่อหน้าที่ EPUB กำหนด class เป็น p.strong หรือ p.em โดยตั้งค่าร่วมกันทั้งสองแบบ ไม่ใช่แท็กตัวหนา/ตัวเอียงที่อยู่ภายในย่อหน้า\n\nตัวอย่าง: <p class=\"em\">ข้อความหลัก <strong>ข้อความเน้น</strong></p>\n\nย่อหน้าทั้งย่อหน้าใช้ค่าจาก Bold / Italic Paragraphs ส่วน strong ที่ซ้อนอยู่ยังคงเป็นตัวหนา แต่ไม่เปลี่ยนแบบอักษรหรือขนาดตามการตั้งค่า Bold Text ทั่วไป",
        inline_strong = "ใช้กำหนดรูปแบบให้แท็ก <strong> และ <b> ที่อยู่ในเนื้อหาทั่วไป โดยไม่ใช่การตั้งค่าของย่อหน้า p.strong\n\nตัวอย่าง: ข้อความ <strong>เน้นตัวหนา</strong> หรือ <b>เน้นตัวหนา</b>\n\nถ้าแท็กเหล่านี้อยู่ภายใน p.strong, p.em หรือ Quotes ระบบจะรักษาแบบอักษรและขนาดตามขอบเขตของข้อความแม่ พร้อมคงความหมายตัวหนาไว้",
        inline_em = "ใช้กำหนดแบบอักษร ขนาด และน้ำหนักของแท็ก <em> และ <i> ในเนื้อหาทั่วไป โดยแยกจากการตั้งค่าของย่อหน้า p.em\n\nตัวอย่าง: ข้อความ <em>เน้นตัวเอียง</em> หรือ <i>เน้นตัวเอียง</i>\n\nหากแท็กอยู่ภายใน p.strong, p.em หรือ Quotes ระบบจะรักษาแบบอักษรและขนาดตามข้อความแม่ พร้อมคงลักษณะตัวเอียงไว้",
        quotes = "ใช้กำหนดรูปแบบตัวอักษรร่วมกันของ Block Quotes และ Bracketing ได้แก่ แบบอักษร น้ำหนัก ขนาด สีข้อความ และระยะบรรทัด ส่วนรูปแบบกรอบและระยะห่างของ Block Quotes ตั้งค่าได้ในหัวข้อย่อยด้านล่าง\\n\\nข้อความทุกระดับภายในกรอบจะยึดแบบอักษรและขนาดตาม Quotes ไม่ถูกการตั้งค่า Bold Text หรือ Italic Text จากภายนอกแทรกแซง ส่วน <strong>/<b> ยังคงตัวหนา และ <em>/<i> ยังคงตัวเอียง\\n\\nตัวอย่าง: <blockquote><p>ข้อความอ้างอิง <em>เน้นตัวเอียง</em></p></blockquote>",
        blockquote_spacing = "กำหนดระยะห่างด้านบนและด้านล่างรอบ Block Quotes แต่ละบล็อก ไม่ใช่ระยะห่างระหว่างย่อหน้าภายในกรอบ เมื่อ Block Quotes อยู่ติดกับ Paragraph ระยะจาก margin ของทั้งสององค์ประกอบอาจยุบรวมกันตามกฎ CSS จึงต้องพิจารณาค่าของทั้งสองกลุ่มร่วมกัน ไม่เปลี่ยน Bracketing",
    }
    if group_help[group.id] then
        table.insert(buttons, {{
            text = "คำอธิบายและตัวอย่างการใช้งาน",
            align = "left",
            callback = function()
                UIManager:show(InfoMessage:new{ text = group_help[group.id] })
            end,
        }})
    end
    for _, property in ipairs(group.properties) do
        local value = current[property]
        local property_label = property_titles[property] or property
        if group.id == "flex_center" and property == "padding-top" then
            property_label = "พื้นที่ว่างก่อนเส้น (Padding Top)"
        elseif group.id == "flex_center" and property == "padding-bottom" then
            property_label = "พื้นที่ว่างหลังเส้น (Padding Bottom)"
        end
        if property == "text-indent" and group.id == "strong_em_paragraphs" then
            property_label = translate("Paragraph indentation")
        end
        local label = property_label .. ": " .. (value and tostring(value) or translate("Not set"))
        local selected_property = property
        table.insert(buttons, {{
            text = label,
            align = "left",
            callback = StyleDiagnostics.guard("create-select-property:" .. tostring(group.id) .. ":" .. tostring(selected_property), function()
                UIManager:close(self.font_style_property_dialog)
                self:onEditFontStyleProperty(group, selected_property)
            end),
        }})
    end
    if group.id == "quotes" then
        local Generator = require("apps/reader/modules/cssstylegenerator")
        table.insert(buttons, {{ text = "— Block Quotes —", enabled = false }})
        for _, subsection_id in ipairs({ "blockquote_appearance", "blockquote_spacing" }) do
            local subsection = Generator.getGroup(subsection_id)
            if subsection then
                local subsection_values = self.font_style_parameters[subsection.id] or {}
                for _, subsection_property in ipairs(subsection.properties) do
                    local selected_property = subsection_property
                    local value = subsection_values[selected_property]
                    local label = (property_titles[selected_property] or selected_property)
                        .. ": " .. (value and tostring(value) or translate("Not set"))
                    table.insert(buttons, {{
                        text = label,
                        align = "left",
                        callback = StyleDiagnostics.guard("create-select-property:" .. subsection.id .. ":" .. selected_property, function()
                            UIManager:close(self.font_style_property_dialog)
                            self:onEditFontStyleProperty(subsection, selected_property)
                        end),
                    }})
                end
            end
        end
    end
    table.insert(buttons, {{
        text = _("Back to selector groups"),
        callback = function()
            UIManager:close(self.font_style_property_dialog)
            self:onShowFontStyleGroups()
        end,
    }})
    self.font_style_property_dialog = ButtonDialog:new{
        title = ({ body = "เนื้อหาทั่วไป", headings = "หัวข้อ", topic_headings = "หัวข้อย่อยในเนื้อหา", paragraph = "ย่อหน้าทั่วไป", first_paragraph = "ย่อหน้าแรกของบท", quote_paragraphs = "ย่อหน้าภายในกรอบคำพูด", bold_class = "ข้อความที่กำหนดเป็นตัวหนา", small_text = "ข้อความขนาดเล็ก", center_line = "ข้อความสั้นกึ่งกลางหน้า", image_containers = "ตำแหน่งและระยะรอบรูปภาพ", chapter_banner = "รูปภาพแบนเนอร์ประจำบท", ending_images = "รูปภาพท้ายเล่ม / ท้ายตอน", volume_cover = "ภาพปกประจำเล่ม", sequence_blocks = "กลุ่มข้อความหรือลำดับเหตุการณ์", footnote_reference = "ตัวเลขอ้างอิงเชิงอรรถ", footnotes_container = "พื้นที่แสดงเชิงอรรถ", footnotes_heading = "หัวข้อเชิงอรรถ", footnotes_list = "ระยะเยื้องรายการเชิงอรรถ", footnotes_item = "ระยะห่างของเชิงอรรถแต่ละรายการ", back_link = "ลิงก์ย้อนกลับจากเชิงอรรถ", strong_em_paragraphs = "ย่อหน้าทั้งย่อหน้าที่เป็นตัวหนา / ตัวเอียง", inline_bold = "ตัวหนาภายในย่อหน้า", inline_italic = "ตัวเอียงภายในย่อหน้า", chapter_titles = "ชื่อบท", chapter_numbers = "เลขบทและป้ายกำกับบท", centered = "ข้อความที่จัดกึ่งกลาง", images = "ขนาดและการจัดวางรูปภาพ", flex_center = "เส้น | ใต้แบนเนอร์", chapter_separators = "เส้นคั่นบทและคั่นฉาก", separator_images = "รูปภาพที่ใช้คั่นบท / คั่นฉาก", quotes = "รูปแบบตัวอักษรในคำพูดและวงเล็บ" })[group.id] or group.title,
        buttons = buttons,
        width = math.floor(Screen:getWidth() * 0.9),
        shrink_unneeded_width = true,
    }
    UIManager:show(self.font_style_property_dialog)
end

function ReaderStyleTweak:onEditFontStyleProperty(group, property)
    local current = self.font_style_parameters[group.id] or {}
    self.font_style_parameters[group.id] = current
    local function saveValue(value)
        current[property] = value ~= "" and value or nil
        UIManager:scheduleIn(0.1, function() self:onEditFontStyleGroup(group) end)
    end
    if property == "font-family" then
        local FontList = require("fontlist")
        FontList:getFontList()
        local bundled, user = {}, {}
        local function addUnique(list, seen, name)
            if not seen[name] then
                seen[name] = true
                table.insert(list, name)
            end
        end
        local bundled_seen, user_seen = {}, {}
        for family_name, faces in pairs(FontList.fontnames or {}) do
            local is_bundled, is_user = false, false
            for _, face in ipairs(faces) do
                local path = face.path or ""
                if path:match("^%./fonts%-thai/") or path:match("^%./fonts/") then
                    is_bundled = true
                else
                    is_user = true
                end
            end
            if is_bundled then addUnique(bundled, bundled_seen, family_name) end
            if is_user then addUnique(user, user_seen, family_name) end
        end
        local sortNames = function(a, b) return a:lower() < b:lower() end
        table.sort(bundled, sortNames)
        table.sort(user, sortNames)
        local buttons = {}
        local function addFontSection(title, names, suffix)
            if #names == 0 then return end
            table.insert(buttons, {{ text = title, enabled = false }})
            for _, family_name in ipairs(names) do
                local selected = family_name
                table.insert(buttons, {{
                    text = selected .. suffix,
                    align = "left",
                    callback = function()
                        UIManager:close(self.font_style_font_dialog)
                        saveValue(selected)
                    end,
                }})
            end
        end
        addFontSection(_("Fonts bundled with this app"), bundled, "  ·  " .. _("Bundled"))
        addFontSection(_("User Fonts"), user, "  ·  " .. _("User"))
        table.insert(buttons, {{
            text = _("Enter custom font family"),
            callback = function()
                UIManager:close(self.font_style_font_dialog)
                self:onEditFontStyleTextValue(group, property, current[property] or "")
            end,
        }})
        table.insert(buttons, {{
            text = _("Back"),
            callback = function()
                UIManager:close(self.font_style_font_dialog)
                self:onEditFontStyleGroup(group)
            end,
        }})
        self.font_style_font_dialog = ButtonDialog:new{
            title = _("Choose font family"),
            buttons = buttons,
            width = math.floor(Screen:getWidth() * 0.9),
            shrink_unneeded_width = true,
        }
        UIManager:show(self.font_style_font_dialog)
        return
    end
    if property == "font-weight" then
        local FontList = require("fontlist")
        FontList:getFontList()
        local family = current["font-family"]
        family = family and (family:match("^%s*([^,]+)") or family)
        family = family and family:match("^%s*(.-)%s*$")
        family = family and family:gsub("^['\"]", ""):gsub("['\"]$", "")
        if not family or not FontList.fontnames[family] then
            UIManager:show(InfoMessage:new{
                text = _("Choose a font family in this selector group first. Available weights are based on that font's installed metadata."),
            })
            return
        end
        -- Infer static CSS weight classes from face/file style names when
        -- available; fall back to FreeType's regular/bold flags otherwise.
        local weight_set = {}
        for _, face in ipairs(FontList.fontnames[family]) do
            local description = (tostring(face.style or "") .. " " .. tostring(face.style_name or "")
                .. " " .. tostring(face.path or "")):lower()
            local weight
            if description:find("thin", 1, true) then
                weight = 100
            elseif description:find("extra.?light") or description:find("ultra.?light") then
                weight = 200
            elseif description:find("light", 1, true) then
                weight = 300
            elseif description:find("medium", 1, true) then
                weight = 500
            elseif description:find("semi.?bold") or description:find("demi.?bold") then
                weight = 600
            elseif description:find("extra.?bold") or description:find("ultra.?bold") then
                weight = 800
            elseif description:find("black", 1, true) or description:find("heavy", 1, true) then
                weight = 900
            elseif description:find("bold", 1, true) or face.bold then
                weight = 700
            elseif description:find("regular", 1, true) or description:find("normal", 1, true) then
                weight = 400
            else
                weight = face.bold and 700 or 400
            end
            weight_set[weight] = true
        end
        local choices = {}
        for weight = 100, 900, 100 do
            if weight_set[weight] then table.insert(choices, tostring(weight)) end
        end
        if #choices == 0 then
            UIManager:show(InfoMessage:new{
                text = _("No regular/bold face information was found for this family. Enter the CSS font-weight value manually."),
            })
            self:onEditFontStyleTextValue(group, property, current[property] or "")
            return
        end
        local buttons = {}
        for _, choice in ipairs(choices) do
            local selected = choice
            table.insert(buttons, {{
                text = selected,
                callback = function()
                    UIManager:close(self.font_style_value_dialog)
                    saveValue(selected)
                end,
            }})
        end
        table.insert(buttons, {{
            text = _("Enter custom value"),
            callback = function()
                UIManager:close(self.font_style_value_dialog)
                self:onEditFontStyleTextValue(group, property, current[property] or "")
            end,
        }})
        self.font_style_value_dialog = ButtonDialog:new{
            title = T(_("Available font weights for %1"), family),
            buttons = buttons,
            width = math.floor(Screen:getWidth() * 0.9),
            shrink_unneeded_width = true,
        }
        UIManager:show(self.font_style_value_dialog)
        return
    end
    if property == "background-color" then
        -- Provide clearly distinguishable grayscale values for e-ink screens.
        -- The previous #F6..#FE range was too close to white to show a
        -- reliable visible change on many grayscale displays.
        -- Keep the picker scoped to the selector group currently being edited.
        -- Preserve the original preset HEX values so existing choices do
        -- not silently change. Add darker shades after the original range.
        local presets = {
            "#FEFEFE", "#FDFDFD", "#FCFCFC", "#FBFBFB", "#FAFAFA",
            "#F9F9F9", "#F8F8F8", "#F7F7F7", "#F6F6F6",
            "#F0F0F0", "#E8E8E8", "#E0E0E0", "#D8D8D8", "#D0D0D0",
            "#C8C8C8", "#C0C0C0", "#B8B8B8", "#B0B0B0", "#A8A8A8", "#A0A0A0",
        }
        local normalized_current = current[property]
        if normalized_current then
            normalized_current = normalized_current:gsub("%s*!important%s*$", ""):upper()
        end
        local buttons = {}
        for index, color in ipairs(presets) do
            local selected = color
            local shade_label
            -- Keep #FAFAFA as the historical default shade; the first
            -- nine entries retain the original lighter/darker labels.
            local midpoint = 5
            if index < midpoint then
                shade_label = T(_("Lighter %1"), midpoint - index)
            elseif index == midpoint then
                shade_label = _("Default shade")
            else
                shade_label = T(_("Darker %1"), index - midpoint)
            end
            table.insert(buttons, {{
                text = shade_label .. "  " .. selected
                    .. (normalized_current == selected and "  ✓" or ""),
                callback = function()
                    UIManager:close(self.font_style_value_dialog)
                    saveValue(selected)
                end,
            }})
        end
        table.insert(buttons, {{
            text = _("Custom HEX color"),
            callback = function()
                UIManager:close(self.font_style_value_dialog)
                self:onEditFontStyleTextValue(group, property, current[property] or "")
            end,
        }})
        table.insert(buttons, {{
            text = _("Clear"),
            callback = function()
                UIManager:close(self.font_style_value_dialog)
                saveValue("")
            end,
        }})
        table.insert(buttons, {{
            text = _("Back"),
            callback = function()
                UIManager:close(self.font_style_value_dialog)
                self:onEditFontStyleGroup(group)
            end,
        }})
        self.font_style_value_dialog = ButtonDialog:new{
            title = _("Choose background color"),
            buttons = buttons,
            width = math.floor(Screen:getWidth() * 0.9),
            shrink_unneeded_width = true,
        }
        UIManager:show(self.font_style_value_dialog)
        return
    end
    local spacing_properties = {
        ["margin-top"] = true,
        ["margin-bottom"] = true,
        ["margin-left"] = true,
        ["margin-right"] = true,
    }
    if spacing_properties[property] then
        local buttons = {}
        for tenths = 0, 20 do
            local selected = string.format("%.1fem", tenths / 10)
            table.insert(buttons, {{
                text = selected .. (current[property] == selected and "  ✓" or ""),
                callback = function()
                    UIManager:close(self.font_style_value_dialog)
                    saveValue(selected)
                end,
            }})
        end
        table.insert(buttons, {{
            text = _("Enter custom value"),
            callback = function()
                UIManager:close(self.font_style_value_dialog)
                self:onEditFontStyleTextValue(group, property, current[property] or "")
            end,
        }})
        table.insert(buttons, {{
            text = _("Clear"),
            callback = function()
                UIManager:close(self.font_style_value_dialog)
                saveValue("")
            end,
        }})
        table.insert(buttons, {{
            text = _("Back"),
            callback = function()
                UIManager:close(self.font_style_value_dialog)
                self:onEditFontStyleGroup(group)
            end,
        }})
        self.font_style_value_dialog = ButtonDialog:new{
            title = T(_("Choose %1"), property),
            buttons = buttons,
            width = math.floor(Screen:getWidth() * 0.9),
            shrink_unneeded_width = true,
        }
        UIManager:show(self.font_style_value_dialog)
        return
    end
    local dropdown_options = {
        ["text-align"] = { "left", "right", "center", "justify", "start", "end" },
        ["text-align-last"] = { "left", "right", "center", "justify", "start", "end" },
        ["word-break"] = { "normal", "break-all", "keep-all", "break-word" },
        ["hyphens"] = { "none", "manual", "auto" },
        ["display"] = { "block", "inline", "inline-block", "none", "flex", "grid" },
        ["box-sizing"] = { "content-box", "border-box" },
    }
    if dropdown_options[property] then
        local buttons = {}
        for _, option in ipairs(dropdown_options[property]) do
            local selected = option
            table.insert(buttons, {{
                text = selected .. (current[property] == selected and "  ✓" or ""),
                callback = function()
                    UIManager:close(self.font_style_value_dialog)
                    saveValue(selected)
                end,
            }})
        end
        table.insert(buttons, {{
            text = _("Clear"),
            callback = function()
                UIManager:close(self.font_style_value_dialog)
                saveValue("")
            end,
        }})
        table.insert(buttons, {{
            text = _("Back"),
            callback = function()
                UIManager:close(self.font_style_value_dialog)
                self:onEditFontStyleGroup(group)
            end,
        }})
        self.font_style_value_dialog = ButtonDialog:new{
            title = T(_("Choose %1"), property),
            buttons = buttons,
            width = math.floor(Screen:getWidth() * 0.9),
            shrink_unneeded_width = true,
        }
        UIManager:show(self.font_style_value_dialog)
        return
    end
    self:onEditFontStyleTextValue(group, property, current[property] or "")
end

function ReaderStyleTweak:onEditFontStyleTextValue(group, property, initial)
    local InputDialog = require("ui/widget/inputdialog")
    local Generator = require("apps/reader/modules/cssstylegenerator")
    local unit_by_property = {
        ["font-size"] = "rem",
        ["text-indent"] = "em",
        ["margin-top"] = "em",
        ["margin-bottom"] = "em",
        ["margin-left"] = "em",
        ["margin-right"] = "em",
        ["padding"] = "em",
        ["padding-left"] = "em",
        ["padding-right"] = "em",
        ["max-width"] = "%",
        ["height"] = "%",
    }
    local unit = unit_by_property[property]
    local input_initial = initial or ""
    if property == "font-size" then
        -- Preserve the unit already used by this CSS declaration. Older
        -- editor versions always appended rem, even when the source used em/px.
        unit = input_initial:match("[%d%.]%s*([%a%%]+)%s*$") or "rem"
    end
    if unit then
        input_initial = input_initial:gsub("%s*" .. unit:gsub("%%", "%%%%") .. "%s*$", "")
    end
    local hints = {
        ["font-size"] = T(_("Enter a number; the unit is fixed to %1."), unit or "rem"),
        ["font-weight"] = _("Use 400 for regular or 700 for bold."),
        ["line-height"] = _("Enter a unitless number, for example 1.7 or 1.9."),
        ["text-indent"] = _("Enter a number; the unit is fixed to em."),
        ["margin-top"] = _("Enter a number; the unit is fixed to em."),
        ["margin-bottom"] = _("Enter a number; the unit is fixed to em."),
        ["margin-left"] = _("Enter a number; the unit is fixed to em."),
        ["margin-right"] = _("Enter a number; the unit is fixed to em."),
        ["padding"] = _("Enter one number; the unit is fixed to em."),
        ["padding-left"] = _("Enter a number; the unit is fixed to em."),
        ["padding-right"] = _("Enter a number; the unit is fixed to em."),
        ["max-width"] = _("Enter a number; the unit is fixed to percent."),
        ["height"] = _("Enter a number; the unit is fixed to percent."),
        ["margin"] = _("Enter a CSS margin value, for example 0 or 0 1em."),
        ["background-color"] = _("Enter a HEX color such as #FAFAFA or #FFF."),
    }
    local dialog
    dialog = InputDialog:new{
        title = T(_("Set %1"), property),
        input = input_initial,
        input_hint = hints[property] or _("Enter a value for this CSS property; leave blank to clear it."),
        input_face = Font:getFace("infont", 16),
        para_direction_rtl = false,
        lang = "en",
        buttons = {{
            {
                text = _("Save"),
                is_enter_default = true,
                callback = function()
                    local value = util.trim(dialog:getInputText() or "")
                    if property == "background-color" and value ~= "" then
                        local hex = value:gsub("^#", "")
                        if not hex:match("^%x%x%x$") and not hex:match("^%x%x%x%x%x%x$") then
                            UIManager:show(InfoMessage:new{
                                text = _("Enter a valid HEX color: #RGB or #RRGGBB."),
                            })
                            return
                        end
                        value = "#" .. hex:upper()
                    end
                    if value ~= "" and unit and value:match("^[%+%-]?%d*%.?%d+$") then
                        value = value .. unit
                    end
                    if value ~= "" then
                        local valid, validation_error = Generator.validateProperty(property, value)
                        if not valid then
                            UIManager:show(InfoMessage:new{ text = tostring(validation_error) })
                            return
                        end
                    end
                    UIManager:close(dialog)
                    self.font_style_parameters[group.id] = self.font_style_parameters[group.id] or {}
                    self.font_style_parameters[group.id][property] = value ~= "" and value or nil
                    UIManager:scheduleIn(0.1, function() self:onEditFontStyleGroup(group) end)
                end,
            },
            {
                text = _("Clear"),
                callback = function()
                    UIManager:close(dialog)
                    self.font_style_parameters[group.id] = self.font_style_parameters[group.id] or {}
                    self.font_style_parameters[group.id][property] = nil
                    UIManager:scheduleIn(0.1, function() self:onEditFontStyleGroup(group) end)
                end,
            },
            {
                text = _("Cancel"),
                callback = function()
                    UIManager:close(dialog)
                    UIManager:scheduleIn(0.1, function() self:onEditFontStyleGroup(group) end)
                end,
            },
        }},
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard(true)
end

function ReaderStyleTweak:onPromptSaveAsNewCss()
    local InputDialog = require("ui/widget/inputdialog")
    local directory = DataStorage:getDataDir() .. "/styletweaks"
    local dialog
    dialog = InputDialog:new{
        title = _("Save as New CSS"),
        input = "MyStyle.css",
        input_hint = _("Enter a new CSS filename. The source stylesheet will not be changed."),
        input_face = Font:getFace("infont", 16),
        para_direction_rtl = false,
        buttons = {{
            {
                text = _("Save"),
                is_enter_default = true,
                callback = function()
                    local filename = util.trim(dialog:getInputText() or "")
                    if filename == "" then
                        UIManager:show(InfoMessage:new{ text = _("Enter a filename.") })
                        return
                    end
                    if not filename:lower():match("%.css$") then filename = filename .. ".css" end
                    if filename:find("[^A-Za-z0-9 _%-%.]") then
                        UIManager:show(InfoMessage:new{ text = _("The filename contains unsupported characters.") })
                        return
                    end
                    local target = directory .. "/" .. filename
                    if lfs.attributes(target, "mode") then
                        UIManager:show(InfoMessage:new{ text = T(_("A CSS file with this name already exists: %1"), filename) })
                        return
                    end
                    UIManager:close(dialog)
                    local ok, err = pcall(function() self:onSaveGeneratedFontStyle(target) end)
                    if not ok then
                        StyleDiagnostics.log("save-as-new-unhandled-error", tostring(err))
                        UIManager:show(InfoMessage:new{ text = T(_("Could not save new stylesheet: %1"), tostring(err)) })
                    end
                end,
            },
            {
                text = _("Cancel"),
                callback = function() UIManager:close(dialog) end,
            },
        }},
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard(true)
end

function ReaderStyleTweak:onSaveGeneratedFontStyle(save_as_path)
    local Generator = require("apps/reader/modules/cssstylegenerator")
    StyleDiagnostics.log("save-begin", "editing=" .. tostring(self.font_style_path ~= nil))
    local cleared = {}
    if self.font_style_original_parameters then
        for group_id, values in pairs(self.font_style_original_parameters) do
            for property, old_value in pairs(values) do
                local new_values = self.font_style_parameters[group_id] or {}
                if old_value ~= nil and (new_values[property] == nil or new_values[property] == "") then
                    cleared[group_id] = cleared[group_id] or {}
                    cleared[group_id][property] = true
                end
            end
        end
    end
    local editing = self.font_style_path ~= nil
    local save_ok, css, err
    if editing then
        local changes = {}
        local has_changes = false
        local original_parameters = self.font_style_original_parameters or {}
        for _, group in ipairs(Generator.groups) do
            local group_id = group.id
            local original_values = original_parameters[group_id] or {}
            local current_values = self.font_style_parameters[group_id] or {}
            for _, property in ipairs(group.properties) do
                local old_value = original_values[property]
                local new_value = current_values[property]
                if old_value ~= new_value then
                    has_changes = true
                    changes[group_id] = changes[group_id] or {}
                    if new_value == nil or new_value == "" then
                        changes[group_id][property] = false
                    else
                        changes[group_id][property] = new_value
                    end
                end
            end
        end
        -- Quotes is one shared context. Whenever a stylesheet is saved,
        -- migrate its full canonical parameter set to both selectors, even if
        -- the user edited another group. This prevents the scope override from
        -- disabling legacy blockquote/bracket declarations without replacement.
        local quotes_group = Generator.getGroup("quotes")
        local current_quote_values = self.font_style_parameters.quotes or {}
        local original_css = self.font_style_original_css or ""
        -- A save made from the unified Quotes editor already writes the
        -- canonical quote values below. Do not run a second full stylesheet
        -- parse for legacy migration in that case; large publisher CSS files
        -- made this synchronous save path unresponsive on e-ink devices.
        local quote_editor_changed = changes.quotes
            or changes.blockquote or changes.blockquote_appearance
            or changes.blockquote_spacing or changes.blockquote_paragraph
            or changes.blockquote_strong_paragraph or changes.blockquote_em_paragraph
            or changes.blockquote_inline_strong or changes.blockquote_inline_em
            or changes.bracket_text
        local quote_sync_needed = not quote_editor_changed and Generator.needsQuoteSync(original_css)
        if quote_sync_needed then has_changes = true end
        if has_changes and (changes.quotes or quote_sync_needed) then
            changes.quotes = changes.quotes or {}
            for _, property in ipairs(quotes_group.properties) do
                local value = current_quote_values[property]
                changes.quotes[property] = value ~= nil and value ~= "" and value or false
            end
        end
        -- A no-op Save must not rewrite the file, create a backup, refresh the
        -- stylesheet index, or trigger a book re-render.
        if not has_changes and not save_as_path then
            StyleDiagnostics.log("save-no-changes", tostring(self.font_style_path))
            self.font_style_parameters = nil
            self.font_style_path = nil
            self.font_style_title = nil
            self.font_style_original_css = nil
            self.font_style_original_parameters = nil
            UIManager:show(Notification:new{ text = _("No changes to save.") })
            return
        end
        local generation_started = os.time()
        StyleDiagnostics.log("save-css-generation-begin", "operation=applyChanges")
        save_ok, css, err = pcall(Generator.applyChanges, self.font_style_original_css or "", changes, function(stage, detail)
            StyleDiagnostics.log("save-css-stage-" .. tostring(stage), tostring(detail or ""))
        end)
        StyleDiagnostics.log("save-css-generation-end",
            "operation=applyChanges; elapsed_seconds=" .. tostring(os.time() - generation_started))
    else
        local generation_started = os.time()
        StyleDiagnostics.log("save-css-generation-begin", "operation=build")
        save_ok, css, err = pcall(Generator.build, self.font_style_parameters, cleared)
        StyleDiagnostics.log("save-css-generation-end",
            "operation=build; elapsed_seconds=" .. tostring(os.time() - generation_started))
    end
    if not save_ok then
        err, css = css, nil
    end
    if not css then
        StyleDiagnostics.log("save-css-failed", tostring(err))
        UIManager:show(InfoMessage:new{ text = tostring(err) })
        self:onShowFontStyleGroups()
        return
    end
    StyleDiagnostics.log("save-css-ok", "bytes=" .. tostring(#css) .. "; editing=" .. tostring(editing))
    local directory = DataStorage:getDataDir() .. "/styletweaks"
    if lfs.attributes(directory, "mode") ~= "directory" then
        local ok, mkdir_err = lfs.mkdir(directory)
        if not ok and lfs.attributes(directory, "mode") ~= "directory" then
            StyleDiagnostics.log("save-mkdir-failed", tostring(mkdir_err))
            UIManager:show(InfoMessage:new{ text = T(_("Could not create stylesheet folder: %1"), tostring(mkdir_err)) })
            return
        end
    end
    local path = save_as_path or self.font_style_path
    if not path then
        local filename = Generator.getDefaultFilename(self.font_style_parameters)
        if not filename then
            UIManager:show(InfoMessage:new{ text = _("Set a font family for Paragraphs, Body, or Headings before generating the file.") })
            self:onShowFontStyleGroups()
            return
        end
        path = directory .. "/" .. filename
        local existing_files = {}
        collectUserCssFiles(directory, existing_files, "")
        local conflicting_file
        for _, entry in ipairs(existing_files) do
            if entry.title:match("([^/]+)$") == filename then
                conflicting_file = entry.title
                break
            end
        end
        if conflicting_file then
            UIManager:show(InfoMessage:new{
                text = T(_("A stylesheet with this filename already exists at %1. Choose another paragraph font so the generator does not overwrite it."), conflicting_file),
            })
            self:onShowFontStyleGroups()
            return
        end
    end
    if save_as_path and lfs.attributes(path, "mode") then
        UIManager:show(InfoMessage:new{ text = T(_("A CSS file with this name already exists: %1"), path:match("([^/]+)$") or path) })
        return
    end
    StyleDiagnostics.log("save-before-write", tostring(path) .. "; bytes=" .. tostring(#css))
    local write_started = os.time()
    local write_call_ok, ok, write_err = pcall(writeUserCssSafely, path, css)
    StyleDiagnostics.log("save-write-duration",
        "elapsed_seconds=" .. tostring(os.time() - write_started))
    if not write_call_ok then
        write_err, ok = ok, false
    end
    if not ok then
        StyleDiagnostics.log("save-write-failed", tostring(write_err))
        UIManager:show(InfoMessage:new{ text = T(_("Could not save stylesheet: %1"), tostring(write_err)) })
        return
    end
    StyleDiagnostics.log("save-write-ok", tostring(path))
    local refresh_ok, refresh_err = pcall(function() self:refreshUserStyleTweaks() end)
    if not refresh_ok then
        StyleDiagnostics.log("save-refresh-failed", tostring(refresh_err))
        UIManager:show(InfoMessage:new{
            text = T(_("Stylesheet was saved, but the Style Tweaks list could not refresh: %1"), tostring(refresh_err)),
        })
        return
    end
    StyleDiagnostics.log("save-refresh-ok")
    local tweak_id = path:match("([^/]+)$")
    local tweak = self.tweaks_by_id and self.tweaks_by_id[tweak_id]
    if not tweak then
        StyleDiagnostics.log("save-apply-missing-tweak", tostring(tweak_id))
        UIManager:show(InfoMessage:new{
            text = _("Stylesheet was saved, but Reader could not register it for this book. Reopen the book's Style Tweaks menu and try again."),
        })
        return
    end

    -- Saving from this editor explicitly means "save and apply". A disabled
    -- master Style Tweaks switch would otherwise silently discard the newly
    -- selected document tweak in updateCssText().
    self.enabled = true
    self.doc_tweaks = self.doc_tweaks or {}
    self.doc_tweaks[tweak_id] = true
    -- User CSS is read from css_path on every rebuild. Clear any legacy inline
    -- cache just in case this item was previously supplied with tweak.css.
    tweak.css = nil
    StyleDiagnostics.log("save-apply-request", "id=" .. tostring(tweak_id)
        .. "; enabled=" .. tostring(self.enabled)
        .. "; document_enabled=" .. tostring(self.doc_tweaks[tweak_id]))
    local apply_ok, apply_err = pcall(function() self:updateCssText(true) end)
    if not apply_ok then
        StyleDiagnostics.log("save-apply-failed", tostring(apply_err))
        UIManager:show(InfoMessage:new{
            text = T(_("Stylesheet was saved, but could not be applied to this book: %1"), tostring(apply_err)),
        })
        return
    end
    StyleDiagnostics.log("save-apply-ok")
    self.font_style_parameters = nil
    self.font_style_path = nil
    self.font_style_title = nil
    self.font_style_original_css = nil
    self.font_style_original_parameters = nil
    local notification_ok, notification_err = pcall(function()
        UIManager:show(Notification:new{ text = _("Style Tweaks saved and applied.") })
    end)
    if not notification_ok then
        StyleDiagnostics.log("save-notification-failed", tostring(notification_err))
    end
    StyleDiagnostics.log("save-complete")
end

function ReaderStyleTweak:onToggleBookTweak(touchmenu_instance, no_notification)
    if self.book_style_tweak then
        -- There is a tweak: toggle it on tap, like other tweaks
        self.book_style_tweak_enabled = not self.book_style_tweak_enabled
        self:updateCssText(true) -- apply it immediately
        if not no_notification then
            -- Same format as for individual tweaks
            local text = _("Book-specific tweak")
            if self.book_style_tweak_enabled then
                text = T(C_("Style tweak", "On: %1"), text)
            else
                text = T(C_("Style tweak", "Off: %1"), text)
            end
            Notification:notify(text)
        end
    else
        -- No tweak defined: launch editor
        self:onEditBookTweak(touchmenu_instance)
    end
    return true
end

local BOOK_TWEAK_SAMPLE_CSS = [[
/* Remove indent from some P used as titles */
p.someTitleClassName {
    text-indent: 0;
}
/* Get in-page footnotes when no tweak works */
.footnoteContainerClassName {
    -cr-hint: footnote-inpage;
}
/* Help getting some alternative ToC when no headings */
.someSeparatorClassName {
    -cr-hint: toc-level1;
    break-before: always;
}
/* Hide annoying content */
DIV.someAdvertisement {
    display: none !important;
}
]]

local BOOK_TWEAK_INPUT_HINT = T([[
/* %1 */

%2]], _("You can add CSS snippets which will be applied only to this book."), BOOK_TWEAK_SAMPLE_CSS)

local CSS_SUGGESTIONS = {
    { _("Long-press for info ⓘ"), _([[
This menu provides a non-exhaustive CSS syntax and properties list. It also shows some KOReader-specific, non-standard CSS features that can be useful with e-books.

Most of these bits are already used by our categorized 'Style tweaks' (found in the top menu). Long-press on any style-tweak option to see its code and its expected results. Should these not be enough to achieve your desired look, you may need to adjust them slightly: tap once on the CSS code-box to copy the code to the clipboard, paste it here and edit it.

Long-press on any item in this popup to get more information on what it does and what it can help solving.

Tap on the item to insert it: you can then edit it and combine it with others.]]), true },

    { _("Matching elements"), {
        { "p.className", _([[
p.className matches a <p> with class='className'.

*.className matches any element with class='className'.

p:not([class]) matches a <p> without any class= attribute.]])},
        { "aside > p", _([[
aside > p matches a <p> children of an <aside> element.

aside p (without any intermediate symbol) matches a <p> descendant of an <aside> element.]])},
        { "p + img", _([[
p + img matches a <img> if its immediate previous sibling is a <p>.

p ~ img matches a <img> if any of its previous siblings is a <p>.]])},

        { "p[name='what']", _([[
[name="what"] matches if the element has the attribute 'name' and its value is exactly 'what'.

[name] matches if the attribute 'name' is present.

[name~="what"] matches if the value of the attribute 'name' contains 'what' as a word (among other words separated by spaces).]])},

        { "p[name*='what' i]", _([[
[name*="what" i] matches any element having the attribute 'name' with a value that contains 'what', case insensitive.

[name^="what"] matches if the attribute value starts with 'what'.

[name$="what"] matches if the attribute value ends with 'what'.]])},

        { "p[_='what']", _([[
Similar in syntax to attribute matching, but matches the inner text of an element.

p[_="what"] matches any <p> whose text is exactly 'what'.

p[_] matches any non-empty <p>.

p:not([_]) matches any empty <p>.

p[_~="what"] matches any <p> that contains the word 'what'.]])},

        { "p[_*='what' i]", _([[
Similar in syntax to attribute matching, but matches the inner text of an element.

p[_*="what" i] matches any <p> that contains 'what', case insensitive.

p[_^="what"] matches any <p> whose text starts with 'what'.
(This can be used to match "Act" or "Scene", or character names in plays, and make them stand out.)

p[_$="what"] matches any <p> whose text ends with 'what'.]])},

        { "p:first-child", _([[
p:first-child matches a <p> that is the first child of its parent.

p:last-child matches a <p> that is the last child of its parent.

p:nth-child(odd) matches any other <p> in a series of sibling <p>.]])},

        { "Tip: use View HTML ⓘ", _([[
On a book page, select some text spanning around (before and after) the element you are interested in, and use 'View HTML'.
In the HTML viewer, long press on tags or text to get a list of selectors matching the element: tap on one of them to copy it to the clipboard.
You can then paste it here with long-press in the text box.]]), true},

    }},

    { _("Common classic properties"), {
        { "font-size: 1urem !important;", _("1rem will enforce your main font size.")},
        { "font-weight: normal !important;", _("Remove bold. Use 'bold' to get bold.")},
        { "hyphens: none !important;", _("Disables hyphenation inside the targeted elements.")},
        { "text-indent: 1.2em !important;", _("1.2em is our default text indentation.")},
        { "break-before: always !important;", _("Start a new page with this element. Use 'avoid' to avoid a new page.")},
        { "color: black !important;", _("Force text to be black.")},
        { "background: transparent !important;", _("Remove any background color.")},
        { "max-width: 50vw !important;", _("Limit an element width to 50% of your screen width (use 'max-height: 50vh' for 50% of the screen height). Can be useful with <img> to limit their size.")},
    }},

    { _("Private CSS properties"), {
        { "-cr-hint: footnote-inpage;", _("When set on a block element containing the target id of a href, this block element will be shown as an in-page footnote.")},
        { "-cr-hint: extend-footnote-inpage;", _("When set on a block element following a block element marked `footnote-inpage`, this block will be shown as part of the same in-page footnote as the previous element. Can be chained across multiple elements following an in-page footnote.")},
        { "-cr-hint: non-linear;", _("Can be set on some specific DocFragments (e.g. DocFragment[id$=_16]) to ignore them in the linear pages flow.")},
        { "-cr-hint: non-linear-combining;", _("Can be set on contiguous footnote blocks to ignore them in the linear pages flow.")},
        { "-cr-hint: toc-level1;", _("When set on an element, its text can be used to build the alternative table of contents. toc-level2 to toc-level6 can be used for nested chapters.")},
        { "-cr-hint: toc-ignore;", _("When set on an element, it will be ignored when building the alternative table of contents.")},
        { "-cr-hint: footnote;", _("Can be set on target of links (<div id='..'>) to have their link trigger as footnote popup, in case KOReader wrongly detect this target is not a footnote.")},
        { "-cr-hint: noteref;", _("Can be set on links (<a href='#..'>) to have them trigger as footnote popups, in case KOReader wrongly detect the links is not to a footnote.")},
        { "-cr-hint: noteref-ignore;", _([[
Can be set on links (<a href='#..'>) to have them NOT trigger footnote popups and in-page footnotes.
If some DocFragment presents an index of names with cross references, resulting in in-page footnotes taking half of these pages, you can avoid this with:
DocFragment[id$=_16] a { -cr-hint: noteref-ignore }]])},
    }},

    { _("Useful 'content:' values"), {
        { _("Caution ⚠"), _([[
Be careful with these: stick them to a proper discriminating selector, like:

span.specificClassName

p[_*="keyword" i]

If used as-is, they will act on ALL elements!]]), true},
        { "::before {content: ' '}", _("Insert a visible space before an element.")},
        { "::before {content: '\\A0 '}", _("Insert a visible non-breakable space before an element, so it sticks to what's before.")},
        { "::before {content: '\\2060'}", _("U+2060 WORD JOINER may act as a glue (like an invisible non-breakable space) before an element, so it sticks to what's before.")},
        { "::before {content: '\\200B'}", _("U+200B ZERO WIDTH SPACE may allow a linebreak before an element, in case the absence of any space prevents that.")},
        { "::before {content: attr(title)}", _("Insert the value of the attribute 'title' at start of an element content.")},
        { "::before {content: '▶ '}", _("Prepend a visible marker.")},
        { "::before {content: '● '}", _("Prepend a visible marker.")},
        { "::before {content: '█ '}", _("Prepend a visible marker.")},
    }},
}

function ReaderStyleTweak:onEditBookTweak(touchmenu_instance)
    local InputDialog = require("ui/widget/inputdialog")
    local editor -- our InputDialog instance
    local tweak_button_id = "editBookTweakButton"
    -- We add a button on the left, which can have 3 states/labels:
    local BUTTON_USE_SAMPLE = _("Use sample")
    local BUTTON_PRETTIFY = _("Prettify")
    local BUTTON_CONDENSE = _("Condense")
    -- Initial button state differs whether we already have some CSS content
    local tweak_button_state = self.book_style_tweak and BUTTON_PRETTIFY or BUTTON_USE_SAMPLE
    local toggle_tweak_button = function(state)
        if state then -- use provided state
            tweak_button_state = state
        else -- natural toggling
            if tweak_button_state == BUTTON_USE_SAMPLE then
                tweak_button_state = BUTTON_PRETTIFY
            elseif tweak_button_state == BUTTON_PRETTIFY then
                tweak_button_state = BUTTON_CONDENSE
            elseif tweak_button_state == BUTTON_CONDENSE then
                tweak_button_state = BUTTON_PRETTIFY
            end
        end
        local tweak_button = editor.button_table:getButtonById(tweak_button_id)
        tweak_button:init()
        editor:refreshButtons()
    end
    -- The Save and Close buttons default behaviour, how they trigger
    -- the callbacks and how they show or not a notification, is not
    -- the most convenient here. We try to tweak that a bit.
    local SAVE_BUTTON_LABEL
    if self.book_style_tweak_enabled or not self.book_style_tweak then
        SAVE_BUTTON_LABEL = _("Apply")
    else
        SAVE_BUTTON_LABEL = _("Save")
    end
    -- This message might be shown by multiple notifications at the
    -- same time: having it similar will make that unnoticed.
    local NOT_MODIFIED_MSG = _("Book tweak not modified.")
    editor = InputDialog:new{
        title =  _("Edit book-specific style tweak"),
        input = self.book_style_tweak or "",
        input_hint = BOOK_TWEAK_INPUT_HINT,
        input_face = Font:getFace("infont", 16), -- same as in TweakInfoWidget
        para_direction_rtl = false,
        lang = "en",
        fullscreen = true,
        condensed = true,
        allow_newline = true,
        cursor_at_end = false,
        add_nav_bar = true,
        scroll_by_pan = true,
        buttons = {{
            -- First buttons on first row (row will be completed with Reset|Save|Close)
            {
                id = tweak_button_id,
                text_func = function()
                    return tweak_button_state -- usable as a label
                end,
                callback = function()
                    if tweak_button_state == BUTTON_USE_SAMPLE then
                        editor:setInputText(BOOK_TWEAK_SAMPLE_CSS, true)
                        -- will have edited_callback() called, which will do toggle_tweak_button()
                    else
                        local css_text = editor:getInputText()
                        css_text = util.prettifyCSS(css_text, tweak_button_state == BUTTON_CONDENSE)
                        editor:setInputText(css_text, true)
                        toggle_tweak_button()
                    end
                end,
            },
            {
                id = "css_suggestions_button_id",
                text = "CSS \u{2261}",
                callback = function()
                    local suggestions_popup_widget
                    local buttons = {}
                    for _, suggestion in ipairs(CSS_SUGGESTIONS) do
                        local title = suggestion[1]
                        local is_submenu, submenu_items, description
                        if type(suggestion[2]) == "table" then
                            is_submenu = true
                            submenu_items = suggestion[2]
                        else
                            description = suggestion[2]
                        end
                        local is_info_only = suggestion[3]
                        local text
                        if is_submenu then -- add the same arrow we use for top menu submenus
                            text = require("ui/widget/menu").getMenuText({text=title, sub_item_table=true})
                        elseif is_info_only then
                            text = title
                        else
                            text = BD.ltr(title) -- CSS code, keep it LTR
                        end
                        table.insert(buttons, {{
                            text = text,
                            id = title,
                            align = "left",
                            callback = function()
                                if is_info_only then
                                    -- No CSS bit to insert, show description also on tap
                                    UIManager:show(InfoMessage:new{ text = description })
                                    return
                                end
                                if not is_submenu then -- insert as-is on tap
                                    UIManager:close(suggestions_popup_widget)
                                    editor:addTextToInput(title)
                                else
                                    local sub_suggestions_popup_widget
                                    local sub_buttons = {}
                                    for _, sub_suggestion in ipairs(submenu_items) do
                                        -- (No 2nd level submenu needed for now)
                                        local sub_title = sub_suggestion[1]
                                        local sub_description = sub_suggestion[2]
                                        local sub_is_info_only = sub_suggestion[3]
                                        local sub_text = sub_is_info_only and sub_title or BD.ltr(sub_title)
                                        table.insert(sub_buttons, {{
                                            text = sub_text,
                                            align = "left",
                                            callback = function()
                                                if sub_is_info_only then
                                                    UIManager:show(InfoMessage:new{ text = sub_description })
                                                    return
                                                end
                                                UIManager:close(sub_suggestions_popup_widget)
                                                UIManager:close(suggestions_popup_widget)
                                                editor:addTextToInput(sub_title)
                                            end,
                                            hold_callback = sub_description and function()
                                                UIManager:show(InfoMessage:new{ text = sub_description })
                                            end,
                                        }})
                                    end
                                    local anchor_func = function()
                                        local d = suggestions_popup_widget:getButtonById(title).dimen:copy()
                                        if BD.mirroredUILayout() then
                                            d.x = d.x - d.w + Size.padding.default
                                        else
                                            d.x = d.x + d.w - Size.padding.default
                                        end
                                        -- As we don't know if we will pop up or down, anchor it on the middle of the item
                                        d.y = d.y + math.floor(d.h / 2)
                                        d.h = 1
                                        return d, true
                                    end
                                    sub_suggestions_popup_widget = ButtonDialog:new{
                                        modal = true, -- needed when keyboard is shown
                                        width = math.floor(Screen:getWidth() * 0.9), -- max width, will get smaller
                                        shrink_unneeded_width = true,
                                        buttons = sub_buttons,
                                        anchor = anchor_func,
                                    }
                                    UIManager:show(sub_suggestions_popup_widget)
                                end
                            end,
                            hold_callback = description and function()
                                UIManager:show(InfoMessage:new{ text = description })
                            end or nil
                        }})
                    end
                    suggestions_popup_widget = ButtonDialog:new{
                        modal = true, -- needed when keyboard is shown
                        width = math.floor(Screen:getWidth() * 0.9), -- max width, will get smaller
                        shrink_unneeded_width = true,
                        buttons = buttons,
                        anchor = function()
                            -- we return prefers_pop_down=true so it pops over the keyboard
                            -- instead of the text if it can
                            return editor.button_table:getButtonById("css_suggestions_button_id").dimen, true
                        end,
                    }
                    UIManager:show(suggestions_popup_widget)
                end,
            },
        }},
        edited_callback = function()
            if not editor then
                -- We might be called while the InputDialog is being
                -- initialized (so not yet assigned to 'editor')
                return
            end
            if #editor:getInputText() == 0 then
                -- No content: show "Use sample"
                if tweak_button_state ~= BUTTON_USE_SAMPLE then
                    toggle_tweak_button(BUTTON_USE_SAMPLE)
                end
            else
                -- Some content: get rid of "Use sample" to not risk
                -- overriding content
                if tweak_button_state == BUTTON_USE_SAMPLE then
                    toggle_tweak_button()
                end
            end
        end,
        -- Store/retrieve view and cursor position callback
        view_pos_callback = function(top_line_num, charpos)
            -- This same callback is called with no arguments on init to retrieve the stored initial position,
            -- and with arguments to store the final position on close.
            if top_line_num and charpos then
                self.book_style_tweak_last_edit_pos = {top_line_num, charpos}
            else
                local prev_pos = self.book_style_tweak_last_edit_pos
                if type(prev_pos) == "table" and prev_pos[1] and prev_pos[2] then
                    return prev_pos[1], prev_pos[2]
                end
                return nil, nil -- no previous position known
            end
        end,
        reset_button_text = _("Restore"),
        reset_callback = function(content) -- Will add a Reset button
            return self.book_style_tweak or "", _("Book tweak restored")
        end,
        save_button_text = SAVE_BUTTON_LABEL,
        close_save_button_text = SAVE_BUTTON_LABEL,
        save_callback = function(content, closing) -- Will add Save/Close buttons
            if content and content == "" then
                content = nil -- we store nil when empty
            end
            local was_empty = self.book_style_tweak == nil
            local is_empty = content == nil
            local tweak_updated = content ~= self.book_style_tweak
            local should_apply = false
            local msg -- returned and shown as a notification by InputDialog
            if was_empty and not is_empty then
                -- Tweak was empty, and so just created: enable book tweak
                -- so it's immediately applied, and checked in the menu
                self.book_style_tweak_enabled = true
                should_apply = true
                msg = _("Book tweak created, applying…")
            elseif is_empty then
                if not was_empty and self.book_style_tweak_enabled then
                    -- Tweak was enabled, but has been emptied: make it
                    -- disabled in the menu, but apply CSS without it
                    should_apply = true
                    msg = _("Book tweak removed, rendering…")
                else
                    msg = _("Book tweak emptied and removed.")
                end
                self.book_style_tweak_enabled = false
            elseif tweak_updated then
                if self.book_style_tweak_enabled then
                    should_apply = true
                    msg = _("Book tweak updated, applying…")
                else
                    msg = _("Book tweak saved (not enabled).")
                end
            else
                msg = NOT_MODIFIED_MSG
            end
            self.book_style_tweak = content
            -- We always close the editor when this callback is called.
            -- If closing=true, InputDialog will call close_callback().
            -- If not, let's do it ourselves.
            if not closing then
                UIManager:close(editor)
            end
            if should_apply then
                -- Let menu be closed and previous page be refreshed,
                -- so one can see how the text is changed by the tweak.
                if touchmenu_instance then
                    touchmenu_instance:closeMenu()
                end
                UIManager:scheduleIn(0.2, function()
                    self:updateCssText(true) -- have it applied
                end)
            else
                if touchmenu_instance then
                    touchmenu_instance:updateItems()
                end
            end
            editor.save_callback_called = true
            return true, msg
        end,
        close_callback = function(close_status)
            -- save_callback() will always have shown some notification,
            -- so don't add another one.
            -- If close_status is false, text was modified but then discarded, and
            -- InputDialog will show our close_discarded_notif_text
            if not editor.save_callback_called and close_status ~= false then
                UIManager:show(Notification:new{
                    text = NOT_MODIFIED_MSG
                })
            end
        end,
        close_discarded_notif_text = NOT_MODIFIED_MSG,
    }
    UIManager:show(editor)
    editor:onShowKeyboard(true)
        -- ignore first hold release, as we may be invoked from hold
end

return ReaderStyleTweak
