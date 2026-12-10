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
        -- These two paragraph selectors intentionally share one control set:
        -- the user's stylesheets commonly give p.strong and p.em identical
        -- paragraph typography. Inline strong/em are separate groups below.
        id = "strong_em_paragraphs",
        title = _("Strong / Em paragraphs"),
        selectors = { "p.strong", "p.em" },
        properties = {
            "font-family", "font-weight", "font-size", "line-height",
            "text-indent",
        },
    },
    {
        id = "inline_strong",
        title = _("Inline Strong"),
        selectors = { "strong" },
        properties = { "font-family", "font-weight" },
        preserve_unlisted_properties = true,
    },
    {
        id = "inline_em",
        title = _("Inline Em"),
        selectors = { "em" },
        properties = { "font-family", "font-weight" },
        -- In particular, do not expose or generate font-style here:
        -- preserve the EPUB's original italic styling.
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
            "blockquote span",
            "blockquote div",
        },
        properties = {
            "font-family", "font-weight", "font-size", "line-height",
            "text-indent",
        },
    },
    {
        -- Keep the paragraph Strong/Em pair together, just like the
        -- corresponding top-level paragraph group.
        id = "blockquote_strong_em_paragraphs",
        title = _("Strong / Em paragraphs inside blockquotes"),
        selectors = { "blockquote p.strong", "blockquote p.em" },
        properties = {
            "font-family", "font-weight", "font-size", "line-height",
            "text-indent",
        },
    },
    {
        id = "blockquote_inline_strong",
        title = _("Inline Strong inside blockquotes"),
        selectors = { "blockquote strong" },
        properties = { "font-family", "font-weight" },
        preserve_unlisted_properties = true,
    },
    {
        id = "blockquote_inline_em",
        title = _("Inline Em inside blockquotes"),
        selectors = { "blockquote em" },
        properties = { "font-family", "font-weight" },
        -- Preserve EPUB italic styling; never force font-style.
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
