# Librera-style Multi-Profile Source Audit for Papa_KoReader

## Scope and baseline

This is a source-only audit. No runtime code, profile data, build workflow, or APK was changed.

- Papa_KoReader repository: `panyarazzi/papa_koreader-thai_fork`
- Stable APK #7 baseline commit: `2137358663af37d857d2614b39d8a6be58bc5929`
- Base submodule commit recorded by that baseline: `cd97cfb6606a26e527a0001b67b6eff8a2570347`
- Audit branch: `research/librera-style-multiprofile-audit`
- Librera source inspected: `panyarazzi/Papa_LibreraReader` (`AppProfile.java`, `PrefFragment2.java`)
- KOReader MultiUser source inspected: `artemartemenko/KOReader_MultiUser.koplugin` (`1-multiuser.lua`, `multiuser.koplugin/main.lua`)
- KOReader application source inspected at the APK #7 commit.

The goal is to transfer Librera's profile lifecycle and data-isolation principles, not to port Java classes or copy Librera's storage implementation into KOReader.

## Executive conclusion

**Librera-style profile separation is feasible in KOReader. A safe in-process profile switch is not a small change.**

KOReader MultiUser already isolates much of the persistent data by redirecting the data directory before startup. Its current switch path deliberately requests a process restart. Librera instead saves the old profile, clears profile-scoped state, finishes the current Activity, and starts a fresh library Activity in the same Android process.

The distinction matters because KOReader's Lua runtime contains module-level singletons, `require()` caches, and path constants captured during module loading. Changing the selected profile or replacing `DataStorage:getDataDir()` after startup does not retarget those objects.

The recommended first implementation should therefore preserve a full KOReader session restart while making it an app-managed transition. A true same-process switch should be treated as a separate, higher-risk architecture project.

## 1. What Librera actually does

### 1.1 Profile identity and storage layout

In `AppProfile.java`, Librera reads the selected profile from `AppSP.get().currentProfile`. The profile's root path is resolved separately, and the active profile is bound to static path fields.

The storage layout is conceptually:

```text
Librera root/
├── Books/                         shared library content
├── Fonts/                         shared fonts
├── dict/                          shared dictionaries
├── profile.<profile-name>/
│   └── device.<device-model>/
│       ├── app-State.json
│       ├── app-CSS.json
│       ├── app-Recent.json
│       ├── app-Progress.json
│       ├── app-Bookmarks.json
│       ├── app-Annotations.json
│       ├── app-Tags.json
│       └── ...
└── ...
```

This gives Librera two useful boundaries:

- Shared content remains outside the profile folder.
- Personal reader state is stored under a profile and, for many files, a device-specific subfolder.

The database name is also profile-aware: `db-<root-path-hash>-<profile>`. The same profile name under a different storage root is treated as a different context.

### 1.2 Save, clear, and reopen sequence

The profile selection handler in `PrefFragment2.java` calls `AppProfile.saveCurrent(a, profile)`, then `reopenLibrary(a)`.

The relevant sequence is:

1. Set the new selected profile name.
2. Save the currently loaded profile state while the existing path fields still point to the old profile.
3. Clear memory caches such as the image cache.
4. Call `AppProfile.clear()`.
5. Finish the old Activity.
6. Start `MainTabs2` again, preserving the current tab.
7. The new Activity initialization calls `AppProfile.init()` and binds the new profile paths.

A subtle but important detail: `saveCurrent()` changes the selected name before calling `save()`, but `save()` writes through the already-bound static file paths. The old context is therefore saved before `clear()` resets the loaded context. This order must not be casually rearranged.

`AppProfile.clear()` itself is relatively small: it clears the loaded profile and root-path markers and resets `AppState.isLoaded`. It does not magically destroy every process singleton. Librera's Activity recreation and subsequent initialization are part of the design.

### 1.3 What this means for KOReader

The reusable idea is not "change a profile string". It is:

**save old context → stop using old context → invalidate profile-bound state → bind new storage context → create a fresh application UI/session.**

## 2. KOReader startup and profile binding

### 2.1 Startup order

At the APK #7 baseline, `reader.lua` performs this order:

1. Load `setupkoenv`.
2. Load `userpatch`.
3. Apply `early_once` and `early` user patches.
4. Load `DataStorage`.
5. Open `G_reader_settings` from `DataStorage:getDataDir()/settings.reader.lua`.
6. Initialize global settings and language/font/UI configuration.
7. Load `UIManager`.
8. Apply late patches.
9. Open the requested document or create FileManager.
10. Enter `UIManager:run()`.

This explains why MultiUser uses an early startup patch: the active profile's data directory must be selected before `reader.lua` opens `G_reader_settings` and before other modules capture paths.

### 2.2 DataStorage is not a runtime profile manager

In `datastorage.lua`:

- `getDataDir()` memoizes its result in the module-local `data_dir`.
- `getFullDataDir()` separately memoizes `full_data_dir`.
- Settings, document-sidecar, hash-sidecar, history, and patches paths are derived from the selected data directory.

The MultiUser startup patch overrides `DataStorage:getDataDir()` for non-default profiles and intercepts the module loader if `datastorage` has not yet been required. This is a startup-time redirection, not a supported live context swap.

Even if the method is replaced later, other modules may already have stored derived paths in local variables. Replacing one function does not update those copies.

## 3. KOReader session shutdown and UI lifecycle

### 3.1 ReaderUI close path

At the baseline, `ReaderUI:onClose()` performs substantial document cleanup:

- Calls `PluginLoader:finalize()`.
- Notifies the device that no book is open.
- Saves reader module settings.
- Flushes the active `DocSettings` object and `G_reader_settings`.
- Updates read-history and collection timestamps.
- Serializes the last displayed page through `DocCache`.
- Broadcasts `CloseDocument`.
- Discards uncommitted document edits where appropriate.
- Closes the document.
- Closes the ReaderUI dialog through `UIManager`.

This is a useful building block for a profile transition from inside a book.

### 3.2 FileManager close path

`FileManager:onClose()`:

- Calls `PluginLoader:finalize()`.
- Broadcasts `SaveSettings`.
- Flushes `G_reader_settings`.
- Closes the FileManager widget.

Its `onCloseWidget()` clears `FileManager.instance`.

### 3.3 What UIManager restart really means

At this baseline:

- `UIManager:flushSettings()` broadcasts `FlushSettings`.
- `UIManager:restartKOReader()` calls `quit(85)`.
- `UIManager:quit()` clears the window stack and task queue, stops ZMQ objects, closes the looper, and returns the exit code.

The restart request is a launcher/process-level convention. It is not an in-process recreation of the ReaderUI or FileManager, and `quit()` does not itself walk every widget through a full `CloseWidget` lifecycle.

The current MultiUser switch therefore relies on the host launcher to end and start the KOReader session. That process boundary is precisely what discards the old Lua module cache and singleton objects.

## 4. KOReader MultiUser implementation

### 4.1 Persistent profile layout

The MultiUser plugin stores a shared `users.lua` with the selected profile and profile metadata. For a non-default profile, its early patch redirects the data directory to:

```text
<shared KOReader root>/
├── users.lua
├── plugins/                 shared plugins
└── users/
    └── <profile>/
        ├── settings/
        ├── docsettings/
        ├── history/
        ├── cache/
        ├── plugins/
        ├── patches/
        └── screenshots/
```

The `default` profile is intentionally not redirected, preserving the existing KOReader data directory as the default user's data.

The startup patch also:
- Publishes `MULTIUSER_CURRENT`, `MULTIUSER_BASE_DIR`, and `MULTIUSER_USERS_FILE`.
- Adds per-profile user-patch loading.
- Merges shared plugins into the profile's plugin discovery.
- Uses a profile-specific plugins directory for private plugins.

Frontlight values are an additional exception: the plugin stores them in shared `users.lua`, keyed by profile name.

### 4.2 Switch implementation

`MultiUser:switchToProfile(name)`:

1. Saves the current profile's frontlight state.
2. Writes `users_data.current = name`.
3. Saves `users.lua`.
4. Calls `UIManager:flushSettings()`.
5. Calls `UIManager:restartKOReader()`.

This is a minimal and coherent startup-context switch. It does not attempt to rebuild KOReader's Lua runtime in place.

### 4.3 Built-in Profiles plugin is a different feature

The built-in `plugins/profiles.koplugin` is not a multi-user storage system. It stores named Dispatcher action presets in `settings/profiles.lua`, and `onProfileExecute()` applies the selected set of actions through Dispatcher.

It does not create independent `G_reader_settings`, history, document metadata, plugin state, or user data roots. Its name should not be confused with MultiUser profiles.

## 5. High-risk boundary: document metadata and reading progress

This is the most important data-isolation issue found in the audit.

### 5.1 Sidecar path capture

At module load, `docsettings.lua` captures:

- `HISTORY_DIR`
- `DOCSETTINGS_DIR`
- `DOCSETTINGS_HASH_DIR`

These values are derived from `DataStorage` once. They are not recomputed every time a book is opened.

### 5.2 Existing sidecar candidate search can cross profile boundaries

`DocSettings:open(doc_path)` builds candidates for:

- A sidecar next to the book (`doc`).
- The profile's `docsettings` directory (`dir`).
- The profile's `hashdocsettings` directory (`hash`).
- Legacy history and legacy metadata locations.

The candidate list includes the book-adjacent `.sdr` location even when the preferred metadata location is `dir` or `hash`. Existing candidates are ordered by modification time (most recently modified first).

Consequently, simply setting `document_metadata_folder = "dir"` does **not** prove strict per-profile isolation if a shared book-adjacent `.sdr` file already exists. It may still be read as a candidate.

A robust multi-profile design must explicitly define the read and write policy for document metadata. For strict isolation, profile-owned candidates must be authoritative and shared book-adjacent metadata must not silently override them. A migration/compatibility policy is needed for existing users.

### 5.3 Shared book files remain shared

KOReader's profile model should not copy or move EPUB/PDF files. Books remain in the user's existing library. Only profile-specific state and metadata should be separated.

## 6. Other module-level state that blocks a simple live switch

| Subsystem | Evidence in source | Consequence for live switching |
|---|---|---|
| Global settings | `reader.lua` opens one `G_reader_settings` object at startup | The object has a fixed settings-file path and loaded values |
| DataStorage | `data_dir` and `full_data_dir` are module-local caches | Replacing the selected profile does not reset every derived path |
| DocSettings | Directory constants and caches are module locals | Must be reloaded or redesigned around a dynamic context |
| ReadHistory | `history_file` is computed at module load; `hist` is a singleton table | Must reload both path and in-memory history |
| ReadCollection | `collection_file`, collection tables, and last-read time are module-level | Must rebuild from the new profile |
| PluginLoader | Memoizes enabled/disabled plugins and loaded instances; plugin modules are in `package.loaded` | Clearing one instance table is not equivalent to unloading all plugin code/state |
| ReaderUI | Holds document, DocSettings, modules, dialogs, and plugin references | Must close completely before a context change |
| FileManager | Has a singleton `FileManager.instance` and profile-dependent settings | Must be closed and recreated |
| Dispatcher / Profiles plugin | Dispatcher registration and plugin settings are cached | Must not retain actions/presets from the old context |
| C engine cache | Android `getCreCacheDir()` uses app-private Android cache storage rather than the profile data root | Rendering cache may remain shared; decide whether this is acceptable and ensure it contains no user-specific state |

A further subtlety: `PluginLoader:finalize()` only clears its `loaded_plugins` reference table. It is not a general Lua module unload operation, and it does not clear every `package.loaded` entry or restore package search paths. The process restart currently supplies that stronger reset.

## 7. Feasibility assessment

| Goal | Assessment | Reason |
|---|---|---|
| Keep the existing KOReader data as `default` | High | MultiUser already follows this approach |
| Isolate settings, history, collections, plugins, patches | High | Startup redirection already provides most of the required structure |
| Preserve one shared Books tree | High | Profile separation does not require copying book files |
| Make the switch save old state before changing context | High | Existing flush and ReaderUI/FileManager close paths provide building blocks |
| Automatically return to KOReader after switching | High | Existing exit-code restart path already asks the launcher to restart |
| Rebuild UI in the same Lua process | Low to medium | Requires explicit teardown/reinitialization of module-level state, package caches, and all captured paths |
| Strictly isolate reading progress for the same physical book file | Medium; needs targeted work | Existing DocSettings candidate search can still read shared book-adjacent metadata |

## 8. Recommended design

### Phase 1 — safe Librera-style experience using a clean process boundary

Keep the existing early profile selection and process restart. Improve the user-facing transition and save sequence:

1. Prevent switching while a document or background operation is in a non-interruptible state.
2. Flush the current ReaderUI/FileManager and profile-owned state.
3. Persist the selected profile only after the old context has been safely flushed, or preserve an explicit old-context handle so the save target cannot change.
4. Request the supported restart exit code.
5. On startup, bind the selected profile before opening global settings or loading profile-dependent modules.
6. Open the normal KOReader home/library UI automatically.

This provides Librera-like behavior from the user's perspective without pretending KOReader can safely hot-swap its Lua runtime.

### Phase 2 — make document metadata isolation explicit

Before calling the system fully multi-profile, define and test:
- Whether progress, bookmarks, highlights, annotations, per-book typography, and reading statistics are per-profile.
- Whether existing book-adjacent `.sdr` files are imported, ignored, or offered for migration.
- How profile-owned metadata is resolved when two profiles open the same EPUB/PDF path.
- Whether shared cover/cache files are acceptable.

This is a correctness requirement, not merely a preference setting.

### Phase 3 — optional same-process session replacement

Only pursue this if avoiding a process restart is still a firm requirement after Phase 1.

It would require a dedicated profile-context abstraction and either:
- refactoring path consumers to resolve paths dynamically, or
- a rigorously defined teardown that clears all affected module singletons and `package.loaded` entries, reloads settings, rebuilds plugin discovery and Dispatcher registrations, and recreates the UI.

The second approach is fragile because Lua modules may hold references to one another and to native engine objects. It should not be attempted as a small patch to `switchToProfile()`.

## 9. Audit verdict

**Use Librera's lifecycle principle, retain KOReader's profile storage mechanism, and do not copy Librera's Java Activity implementation.**

The strongest and safest route is to make the existing MultiUser restart a controlled application-level profile transition, then close the document-metadata isolation gap. A same-process switch is technically conceivable only after a much broader refactor; current source does not expose a complete reset API for the KOReader Lua session.

No APK build is warranted for this documentation-only audit branch.

## Source references

### Papa_KoReader APK #7 baseline
- [reader.lua](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/reader.lua)
- [datastorage.lua](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/datastorage.lua)
- [UIManager](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/frontend/ui/uimanager.lua)
- [ReaderUI](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/frontend/apps/reader/readerui.lua)
- [FileManager](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/frontend/apps/filemanager/filemanager.lua)
- [DocSettings](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/frontend/docsettings.lua)
- [LuaSettings](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/frontend/luasettings.lua)
- [ReadHistory](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/frontend/readhistory.lua)
- [ReadCollection](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/frontend/readcollection.lua)
- [PluginLoader](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/frontend/pluginloader.lua)
- [Built-in Profiles plugin](https://github.com/panyarazzi/papa_koreader-thai_fork/blob/2137358663af37d857d2614b39d8a6be58bc5929/plugins/profiles.koplugin/main.lua)

### Librera project source
- [AppProfile.java](https://github.com/panyarazzi/Papa_LibreraReader/blob/master/app/src/main/java/com/foobnix/model/AppProfile.java)
- [PrefFragment2.java](https://github.com/panyarazzi/Papa_LibreraReader/blob/master/app/src/main/java/com/foobnix/ui2/fragment/PrefFragment2.java)

### KOReader MultiUser plugin
- [Startup patch](https://github.com/artemartemenko/KOReader_MultiUser.koplugin/blob/main/1-multiuser.lua)
- [Plugin main.lua](https://github.com/artemartemenko/KOReader_MultiUser.koplugin/blob/main/multiuser.koplugin/main.lua)
- [Third-party API notes](https://github.com/artemartemenko/KOReader_MultiUser.koplugin/blob/main/THIRDPARTY_API.txt)
