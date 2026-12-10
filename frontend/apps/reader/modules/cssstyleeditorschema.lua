-- Selector and property schema for the Visual CSS Editor.
-- This module describes only the editor's supported controls. It does not
-- parse, normalize, or rewrite CSS; the source-preserving CSS adapter will
-- consume this schema and leave unrecognized rules/declarations untouched.

local _ = require("gettext")

return {
    {
        id = "body",
        title = _("Body and general text layout"),
        selectors = { "body" },
        properties = {
            "text-align", "text-align-last", "word-break", "hyphens",
            "-webkit-hyphens",
        },
    },
    {
        id = "paragraph",
        title = _("Normal paragraphs"),
        selectors = {
            "p:not(.strong):not(.em)",
            ".body-text",
            ".p-body-text",
        },
        properties = {
            "font-family", "font-weight", "font-size", "line-height",
            "text-indent", "text-align", "text-align-last", "word-break",
            "hyphens", "-webkit-hyphens",
        },
    },
    {
        id = "headings",
        title = _("Headings (h1-h6)"),
        selectors = { "h1", "h2", "h3", "h4", "h5", "h6" },
        properties = {
            "font-family", "font-weight", "font-size", "line-height",
            "text-indent",
        },
    },
    {
        id = "chapter_title",
        title = _("Chapter titles (h2)"),
        selectors = { "h2" },
        properties = {
            "text-align", "text-align-last", "text-indent",
            "line-height", "margin-left", "margin-right",
        },
    },
    {
        id = "strong_em_paragraphs",
        title = _("Strong / Em paragraphs"),
        selectors = { "p.strong", "p.em" },
        properties = {
            "font-family", "font-weight", "font-size", "line-height",
            "text-indent",
        },
    },
    {
        id = "inline_strong_em",
        title = _("Inline Strong / Em"),
        selectors = { "strong", "em" },
        properties = {
            "font-family", "font-weight",
        },
        preserve_unlisted_properties = true,
    },
    {
        id = "blockquote",
        title = _("Blockquote"),
        selectors = { "blockquote" },
        properties = {
            "font-family", "font-weight", "font-size", "line-height",
            "text-indent", "text-align", "text-align-last",
            "background-color", "padding", "margin", "box-sizing",
        },
    },
    {
        id = "blockquote_contents",
        title = _("Blockquote contents"),
        selectors = {
            "blockquote p",
            "blockquote p.strong",
            "blockquote p.em",
            "blockquote span",
            "blockquote div",
        },
        properties = {
            "font-family", "font-weight", "font-size", "line-height",
            "text-indent",
        },
    },
    {
        id = "blockquote_inline_strong",
        title = _("Strong text inside blockquotes"),
        selectors = { "blockquote strong" },
        properties = { "font-family", "font-weight" },
        preserve_unlisted_properties = true,
    },
    {
        id = "blockquote_inline_em",
        title = _("Emphasized text inside blockquotes"),
        selectors = { "blockquote em" },
        properties = { "font-family", "font-weight" },
        preserve_unlisted_properties = true,
    },
    {
        id = "centered",
        title = _("Centered text and chapter separators"),
        selectors = { ".center", "p.center", "div.center", "center" },
        properties = {
            "text-align", "text-align-last", "text-indent",
        },
    },
    {
        id = "images",
        title = _("Images and illustrations"),
        selectors = { "img", "svg" },
        properties = { "max-width", "height" },
    },
    {
        id = "centered_images",
        title = _("Images inside centered elements"),
        selectors = {
            ".center img",
            "p.center img",
            "div.center img",
            "center img",
        },
        properties = { "display", "max-width", "height" },
    },
    {
        id = "bracket_text",
        title = _("Bracket text"),
        selectors = { "span.bracket-text" },
        properties = {
            "font-family", "font-weight", "font-size",
            "background-color", "display", "box-shadow",
        },
    },
}
