-- Build metadata embedded in each Papa_KoReader APK.
-- The Android APK workflow replaces the revision and run-number placeholders
-- before packaging, so this information is available offline in Help > About.

local BuildInfo = {
    label = "papa_koreader-thai_@REVISION@-#@BUILD_NUMBER@",
    notes = {
        "• Thai fiction word-breaking support with the bundled Thai word lists.",
        "• Bundled Sarabun and additional Thai fonts for the reader interface and EPUB styling workflows.",
        "• FCParagraph CSS family aliases: FCParagraph, FCParagraph Ext, and FCParagraph Cond.",
        "• FCParagraph aliases are available for explicit EPUB User Style Tweaks; they do not override a book's default CSS.",
        "• Font weight and style selection still depend on the EPUB markup, CSS, and the font files available in the book.",
    },
}

return BuildInfo
