# Multi-profile Phase 1 implementation

This change adds the first safe profile lifecycle layer to Papa_KoReader.

## What changes

- The active profile is selected before `G_reader_settings` is opened.
- The existing default KOReader data directory remains the `default` profile.
- Additional profiles use `<KOReader data root>/users/<profile>/` for settings, history, plugins, patches, caches, and document metadata directories.
- The shared Books tree is not copied, moved, or duplicated.
- Shared user plugins and shared patches remain discoverable; profile-local plugins and patches are loaded from the selected profile.
- Profile switching explicitly closes the active ReaderUI or FileManager before changing the selected profile and requesting KOReader's supported process restart (exit code 85).
- The profile selection file is written through a temporary file and renamed into place.

## Important boundary

This is Phase 1, not the final strict reading-data isolation change. KOReader's existing DocSettings candidate search can still discover a book-adjacent `.sdr` sidecar. Phase 2 must make profile-owned sidecars authoritative and define a non-destructive migration policy for existing sidecars. Until that work is complete, do not claim that two profiles opening the same book path have fully isolated reading progress.

## Verification in CI

The Android workflow syntax-checks `reader.lua`, the startup profile bootstrap, and the MultiUser plugin with LuaJIT before building the APK. The existing Thai word-break test and APK/font verification remain in place.

## Upstream basis

The profile layout and menu implementation are adapted from the GPL-3.0 KOReader MultiUser plugin:
https://github.com/artemartemenko/KOReader_MultiUser.koplugin

The startup integration is adapted to Papa_KoReader's packaged source layout and startup order.
