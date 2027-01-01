# Local verification report

This is a development build for macOS 14 or newer. All document tests used disposable fictional inputs. The [release checks](#release-checks) distinguish live services, simulated conditions and tests that still need equipment or credentials.

## Reproduction

Test machine — Apple M3, macOS 27.3, arm64, Apple Swift 6.4, Command Line Tools, macOS 27 SDK. No full Xcode installation or external packages were used. The installed tools lacked the SwiftData macro implementation, so the app uses the system SQLite library. The scripts supply the local Swift Testing macro search path when needed.

| Check | Observed result |
| --- | --- |
| `Scripts/test.sh --no-parallel` | v0.2.1 build 4 passed 92 tests in 16.728 s from a clean copy. The build 3 baseline passed 90 tests in 11.230 s on this run. |
| `Scripts/build.sh` | Release compilation and local ad-hoc signing passed. The script strips local debug paths before signing. |
| `codesign --verify --strict --verbose=2` | Passed on the staged bundle and a clean ZIP extraction. The loose app passes ordinary verification. See the Finder metadata caveat below. |
| `Scripts/demo.sh` | The five-frame GIF combines Quick Organise screenshots with the integration test’s filenames and paths. The test verifies the edited move, blocked invoice and byte-for-byte restore after reopening the database. |
| `plutil -lint` and `bash -n` | The app property list, entitlements, localisations and four shell scripts passed. |

The repeat run used a clean source archive and a separate build directory. The Command Line Tools linker issued missing search-path warnings for optional developer library and framework directories. Compilation, linking and test execution still succeeded.

The packaging script checks the executable for home and temporary build paths. The repository excludes build products, databases and raw logs. The six [screenshots](docs/images) show an isolated v0.2.1 session with fictional files. In Quick Organise, confirming the edited lab moved it byte for byte. The occupied invoice name disabled Confirm. Undo restored the lab at its original path, and both invoices matched their original bytes. The [walkthrough](docs/images/walkthrough.gif) uses three of these captures. Its renderer reads the checked-in images and test output without recording the screen.

## DocFlow v0.2.1 build 4 · 1 January 2027

**Naming.** The same 20 cases went from 18 to 20 expected results, including two abstentions. Both misses informed the fixes, so this is now a regression check. The 90-document benchmark and its labels were unchanged. Built-in rules matched 45 of 50 categories and configured rules matched 50 of 50. Both matched 45 of 50 expected paths and ignored all ten unrelated files.

**Approval.** In a six-row batch, only the invoice and the clearly identified lab named `文件.pdf` started selected. The shorter name for `ECON3092-Lab-02-export36.pdf` matched the heading “ECON3092 Lab 2” but stayed unchecked. Two duplicates and a document with conflicting course codes also stayed unchecked. Additional tests cover zero-padded lectures and coursework, invoice IDs, dates, numbered Chinese filenames and custom rules.

**Keyboard and accessibility.** Tests used copies of the extracted app signed with a separate identifier and connected to fictional folders. Opening Quick Organise selected the filename after the panel appeared. Tab and Shift-Tab navigated the folder controls. Escape left the draft in Review. Focusing the subfolder in either view kept conflicting suggestions blocked. An explicit menu choice resolved the conflict, and restoring automatic mode blocked it again. An invalid `.docx` draft for a PDF stayed invalid across views. Pasting the corrected name produced one `.pdf` extension. The English and Simplified Chinese checks covered selected keyboard paths, visible focus and accessibility labels. All seven test files matched their original bytes, the destination was empty and SQLite reported a clean integrity check.

**OCR.** A 55-page raster PDF exposed redundant progress indicators in Review and repeated status text in Quick Organise. The updated interface exposed one labelled indicator in each empty view. The open panel kept its existing focus when new results arrived. This checks feedback during OCR. Processing time still depends on the document and Vision startup.

**Packaging.** The clean release, strict signature check on a fresh ZIP extraction and local hardened-runtime rehearsal passed. Both desktop shortcuts pointed to the same app and passed ordinary signature verification. The loose copy in Documents acquired `com.apple.FinderInfo`, which prevented strict verification there. Its files matched the verified extraction byte for byte. The app ZIP SHA-256 is `020cf1e9b3331e01e3001b2b4ec0086ffe0593f217c0fc781a52278e60e2ff56`.

**Limits.** Tests used one Mac and ad-hoc signing. Automation verified Tab from Subfolder to Full paths in Review and Shift-Tab from Subfolder to the folder menu. It did not reliably show reverse focus leaving Full paths. VoiceOver speech, physical drive removal, live cloud changes, macOS 14 runtime behaviour, Developer ID signing and Apple notarisation remain unverified.

## DocFlow v0.2.1 build 3 · 1 January 2027

This local build keeps the macOS 14 deployment target and existing SQLite schema. The tests used fictional files and a separate sandbox. For native trials, copies of the extracted app were re-signed with an isolated identifier. The setup picker trial used a test build that started the picker in the fictional folders. The light-mode copy set its own appearance and window size. The release ZIP contains neither change.

### Review and recovery

| Check | Observed result |
| --- | --- |
| First run and upgrade | Both picker selections persisted despite an accessibility driver timeout. Reopening the original build restored the folders. An existing document appeared only after an explicit scan. Opening the same seven-item queue with the patch restored the grants and flagged two previously preselected conflicts, one lab number and one invoice number. The upgrade compares stored names without rereading documents. |
| Quick Organise | Pasting `COMP7332 – Lecture 12.pdf` previously produced a repeated extension. The first correction fixed the destination but still showed an extra suffix beside the focused field. The final field accepts either form and **Destination** shows one extension. Tabbing out shows the editable stem. The inspector and batch use the complete name. A true repeated suffix stays visible and blocks confirmation. |
| Keyboard and languages | Checked ⇧⌘O, ⌘A, paste, Tab, Shift-Tab, Escape, Return, ⌥⌘I, the accessibility tree and focus indicators. Inspected English and Simplified Chinese in dark and light appearances, including 950 × 620 point content and a 1,200-point-wide window. Long Chinese names produced a length warning instead of a misleading slash warning. Returning to the original name cleared it. A manual bilingual folder survived a rename. Choosing automatic restored live routing. |
| Blocked actions | Removing the test destination disabled Confirm, Approve and batch review. Restoring that folder enabled them again. Return on an occupied name left the queue intact. The suggested available name changed only the draft. The reserved file retained its original bytes. |
| Moves and Undo | Across successive builds, a single keyboard approval and a nine-file batch moved the exact reviewed files, including an edited Word path. The final ZIP trial moved four of seven, including an edited PDF and a PowerPoint file under `Coursework/讲义`. Two number conflicts and an ambiguous suffix stayed unchecked. After quitting and reopening, History offered just that batch. All 14 moves and restores matched the expected paths and bytes. The test database passed its integrity check with 14 actions marked undone. |

### Naming and intake

The [90-document evaluation](#evaluation-with-90-synthetic-documents) kept its original labels. A shorter name is offered for a recognised numbered suffix only when the remaining title agrees with the document and the suffix is absent from the text. The row starts unchecked even with a custom folder rule. Group letters, reference codes, bare numbers, dates and descriptive qualifiers have separate preservation cases. A slide number and a lecture number can legitimately differ.

The 20 inputs and expected paths in `heldOutNamingAudit` were fixed before this naming pass. The initial comparison rose from **13/20 to 18/20**, and the final rerun retained 18/20. These are filename and text pairs passed directly to the classifier. They include two expected abstentions and do not measure OCR. The two remaining differences kept `ECON3092-Lab-02-export36.pdf` and `文件.pdf` in the correct folders. The reference expected a normalised lab number and a replacement for a generic Chinese filename. These cases now serve as regression tests.

In `bulkScanAndUnchangedRescan`, 600 files formed 300 identical pairs. The filename indices differed from the document numbers. All 600 retained their names, stayed unchecked and reported a warning. Explicitly assigning a shared path to each pair also reported all 600 competing targets. The scan took 423.4 ms, unchanged rescan 9.2 ms and initial batch preview 47.4 ms.

With a 16 KB text PDF and a 28-page scanned PDF arriving together, v0.2.0 published both after 3.63 s. Two patched trials published the small file after 1.15 and 1.14 s and the scan after 3.95 and 4.03 s. Times come from polling the isolated queue every 100 ms. Quick Organise showed progress and retained the active draft. Mixed arrivals give PDFs up to 256 KiB one turn first, then recheck the deferred files. Size is a heuristic. This improves time to the first reviewable file in this example. The scan still takes time, and cold Vision requests and validation behind an active reader can still be slow.

### Local build and limitations

The clean release, extracted ZIP, ad-hoc hardened-runtime check and byte comparison of the regenerated demo passed. The six packaged files matched the extracted copy. Only the sandbox, selected-file access and app-scoped bookmark entitlements were present. Both desktop shortcuts resolve to the v0.2.1 executable. Ordinary verification passed. The loose app initially passed strict checking too, then the Documents file provider added `com.apple.FinderInfo`. Strict verification failed on that metadata. A fresh ZIP extraction outside the managed folder passed. The local ZIP SHA-256 is `0c6a6c80f836480cdc16364112daa38921b9da0ae2a8b6a54c848d140761e977`.

No live VoiceOver speech, input-method composition, physical monitor changes, external-drive unplug, system privacy revocation or live cloud-provider transition was exercised in this pass. Permission loss, cross-volume refusal and interrupted moves were covered by local tests. This run used one Mac. Hosted CI, distribution signing and notarisation were outside scope.

## DocFlow v0.2.0 · 31 December 2026 – 1 January 2027

### What changed and why

| Milestone | Result |
| --- | --- |
| 0 · Baseline | The existing checkout, including uncommitted fixes, built and passed all 65 tests. The new workflow reuses the SQLite workspace, reader, review inspector and move journal. |
| 1 · Detection | [FSEvents](https://developer.apple.com/library/archive/documentation/Darwin/Conceptual/FSEvents_ProgGuide/UsingtheFSEventsFramework/UsingtheFSEventsFramework.html) signals a possible change. The app coalesces events for 160 ms and checks the authorised inventory. It waits about 650 ms for a second unchanged observation and bounds the follow-up checks. Rescans after wake and periodic checks cover missed events. |
| 2 · Naming | Deterministic rules use headings, codes, versions and numbers. A descriptive original can win. Strong contradictions require a folder choice. See the [exact-path tradeoff](#evaluation-with-90-synthetic-documents) before interpreting the category scores. |
| 3 · Live folders | A main-actor draft per review ID keeps a manual override separate. Each edit cancels the pending check, changes its ID and starts a 175 ms delay. When intake is busy, a preliminary folder uses saved evidence without reading the file. Only the current validated result can enable confirmation. |
| 4 · Quick Organise | A transient SwiftUI popover on a native status item displays a count without notifications or a global hotkey. The [review window](https://developer.apple.com/documentation/swiftui/window) can close independently. A test caught the app quitting on close. The [application delegate](https://developer.apple.com/documentation/appkit/nsapplicationdelegate/applicationshouldterminateafterlastwindowclosed(_:)) now keeps monitoring active. |
| 5 · Integration | Review and Quick Organise share the same draft. Batch review snapshots the actual edits. A changed draft, conflicting name or failed safety check skips that row. Another valid selection can proceed. |
| 6 · Verification | The clean run added 16 passing tests. Release compilation, local hardened runtime, ZIP verification and demo reproduction passed. Platform and equipment limits are listed below. |

Changes relative to the starting working tree are in `App/Info.plist`, Simplified Chinese strings, the two project guides, and these Swift files.

- **DocFlow** — BatchSelection, DocFlow, DocumentReview, FolderEvents, InterfaceLanguage and QuickOrganise.
- **DocFlowCore** — Batch, Classifier, Draft, Moves, Reader, Watch and Workspace.
- **DocFlowCoreTests** — BatchTests, Benchmark, DraftTests, ReaderTests, RuleTests and WatchTests.

### Native app trials

These used isolated release builds, separate bundle IDs and disposable local databases. Test-only hooks connected synthetic folders through the app's workspace, recorded timestamps and captured the popover content. The hooks are absent from the release app. The trials ran across successive fixes. The final busy-worker check repeated the edit, move and undo flow. The entire UI matrix was not repeated on the packaged executable.

**First launch and folder selection.** A copy of the packaged executable, re-signed under a separate ID without test hooks, showed the setup screen and opened Folders from Quick Organise. For the two native picker trials a test copy set only the starting directories to disposable folders. After each selection, the accessibility driver timed out. A process sample showed the main thread waiting for events, and the test database had saved the selection. Relaunching after each picker restored access. The existing PDF appeared only after **Scan existing files**, and Reject left it unchanged. A new lecture then arrived automatically. Confirm and Undo preserved both PDFs byte for byte without a repeat prompt.

| Scenario | Observed result |
| --- | --- |
| A · New download | The lecture appeared as `COMP4128 – Lecture 5.pdf` under `University/COMP4128/Lectures`. A single confirmation filed it. Menu bar Undo restored the original name, location and bytes. With Review closed, the same process detected a new file, filed it and undid it. |
| B · Edit | On an ambiguous `download.pdf`, changing `COMP4128 – Lecture 5` to `COMP4129 – Lab 4` switched the folder to `University/COMP4129/Labs`. Preview and Review shared edits in both directions. The confirmed file matched the displayed path and original bytes. |
| C · Override | A typed and a picked folder each survived further edits. **Use automatic** restored the lab recommendation. **Keep original**, Later and Escape left the source in place. |
| D · Burst | Twenty arrivals produced a single queue count of 20 without a popup. Two edited names started unchecked. Selecting those and deselecting one other moved exactly 19. After batch Undo, all 24 checked hashes matched, including four unrelated files. |
| E · Conflict | An existing `Invoice 3401.pdf` blocked Confirm and Return. Choosing the proposed `Invoice 3401 (2).pdf` allowed a separate move. Both files retained their expected contents. Renaming the destination disabled Confirm. Restoring it re-enabled the intact draft. The popover now has one reconnect link and omits a redundant empty match. |
| F · Focus | A second disposable app retained focus during arrival. Typing and Command-A replacement worked. The panel opened on demand and dismissed with Escape. Tab, Shift-Tab and valid Return were exercised. The inspector kept focus when a second document arrived. |
| G · Localisation and layout | Checked English and Simplified Chinese in light and dark, long names and paths, accessible control names, warning text and 950- and 1320-point review widths. The 266 Chinese keys were unique and nonempty with matching placeholders. English uses source strings. |

The locally generated `dist/Interface/v0.2/` contains popover captures from these trials. Compare `collision-before.png` and `collision-after.png` for the clipped explanation, `offline-before.png` and `offline-after.png` for reconnection, and `busy.png` and `ready.png` for the same draft before and after validation. These images contain only fictional data and are outside both ZIP files.

### Responsiveness and remaining waits

The six sandbox trials wrote one small digital PDF (about 7 KB) at a time from outside a warmed app, with Review open and no pending rows. Timing started before writing and ended at each app marker. The inspector's SwiftUI appearance is a proxy for a visible suggestion. It excludes the time a person takes to open the popover.

| Elapsed from write start | Median | Slowest |
| --- | ---: | ---: |
| First inventory published | 206 ms | 647 ms |
| Stable queue entry | 928 ms | 1,367 ms |
| Inspector appeared | 968 ms | 1,408 ms |
| Destination validated | 1,148 ms | 1,591 ms |

- A separate event probe used the production stream with five external writes and one burst of twenty. Six callbacks arrived in 16–140 ms (median 137 ms). Its own writes caused zero callbacks. Over 5.19 seconds the probe used 0.01 s user CPU, 0.03 s system CPU and about 6 MiB peak resident memory. This short probe cannot predict battery use.
- Five idle edits took a median of 187 ms and a maximum of 189 ms from the first text-change marker to the first validated result. During another document's OCR one edit originally waited 4.14 seconds. With the fix, deliberately holding the worker produced a preliminary lab folder in 195 ms. Confirm stayed disabled until validation at 10.26 seconds. The source remained unchanged during the wait. After release, confirmation and Undo preserved both files.
- `Scripts/test.sh --filter quickOrganiseStages` runs eleven digital lecture PDFs, discarding the first timing. The test checks the proposed paths and restores each file. The following debug-build stage times overlap. The inventory rows include work timed separately, and the test calls the second inventory directly, without the app timer.

| Stage, ten warm runs | Median ms | Slowest ms |
| --- | ---: | ---: |
| Metadata | 0.003 | 0.005 |
| Hash and read | 0.063 | 0.075 |
| PDF extraction | 0.327 | 0.490 |
| Classification and naming | 0.161 | 0.179 |
| First inventory | 0.612 | 0.785 |
| Stable inventory including analysis | 1.707 | 1.971 |
| Edited name and destination validation | 0.538 | 0.728 |
| Prepare move | 0.121 | 0.185 |
| Approved move and journal | 1.411 | 1.590 |

An additional optimised, instrumented copy of the classifier ran 100 numbered lecture headings after ten warm-ups. Classification and parsing outside the final name helper took 0.064 ms median and 0.117 ms maximum. Final name choice, formatting and component checks took 0.027 ms median and 0.050 ms maximum. This separate microbenchmark excludes file access. In the full suite, `bulkScanAndUnchangedRescan` measured 389.6 ms for 600 PDFs in 300 identical pairs, 8.5 ms for an unchanged scan and 3.9 ms for batch conflict review. All 600 were flagged.

**OCR remains variable.** Three fresh processes each made six accurate Vision requests for the same fictional PNG. First calls took 35,788, 159 and 139 ms. The 15 subsequent calls took 75 ms median and 82 ms maximum. On the slow run decoding took 8 ms and request setup took 5 ms. The delay was inside Vision's synchronous request. The underlying system cause is unknown. Short digital lab, invoice and CV headings now avoid unnecessary OCR. Scans and sparse image overlays still receive OCR. There is no background warm-up. A slow reader can delay new queue entries and final checks, even while other drafts remain editable.

### Safety, packaging and limits

**Upgrade check.** A standalone build of the starting v0.1 core created a fictional SQLite database with two folders, a custom invoice rule, a pending item and a completed lecture move. A separate process built from the final v0.2 core reopened it. The queue and history IDs matched, the invoice rule still supplied the folder after editing, and Undo restored the lecture. Both original PDFs compared byte for byte. This test used local, unscoped folders. The production database and its bookmarks were never opened.

The final review checked cancellation, outdated drafts, matching edited paths, file identity, hashing, exclusive same-volume rename, confirmation, interrupted operations and Undo. Preview did not create folders. No unapproved moves or silent overwrites were observed. Saved suggestions may include derived details such as a lecture topic. Text-rule matches retain condition IDs. The raw OCR and document text are not stored for reclassification. The signed entitlements cover only sandboxing, app-scoped bookmarks and user-selected read/write access.

The 53-file source archive includes the working source, tests, scripts, configuration and public documentation. The app ZIP contains the executable, property list, signature, icon and two localisation files. Archive inspection found no private documents, databases, local build paths or test hooks. The deployment target is macOS 14.0. Both existing desktop aliases resolve to the same v0.2.0 executable as the verified ZIP. Ordinary signature verification passed on both. In Documents the file provider reapplied `com.apple.FinderInfo` to a disposable copy within two seconds. This metadata causes strict verification of the loose bundle to fail. A clean extraction outside provider-managed storage passed strict verification.

**Coverage limits.** Quick Organise opened through the in-app ⇧⌘O command. A physical menu bar click, real input-method composition, complete VoiceOver navigation, physical small and multi-display configurations, full-screen behaviour and actual sleep/wake were not verified. The picker trials did not verify continuous first-run navigation or access to protected personal folders. There was no real permission revocation, drive unplug, provider download or shared-folder test in this run. No other macOS version, hosted CI, Developer ID signing or notarisation was used. An atomic replacement at the same path as an excluded file is treated as an edit until an explicit scan or an observed absence.

**Next for v0.3.** Test ambiguous suffixes and distinct CV names on a second labelled corpus. Measure queue delays with mixed digital and scanned files. Then verify input methods, VoiceOver and physical drive reconnection before broadening distribution.

The dated entries below describe earlier versions. The 90-document evaluation table is updated for v0.2.1.

## Release review · 30 December 2026

The starting revision passed 59 tests. The six new tests cover a missing destination, a replacement watch, two recovery paths, a scanned invoice with a selectable footer and repeated images in Office files. The local release uses an ad-hoc signature. The separate hardened runtime check uses `Scripts/notarize.sh --check`, which submits nothing.

### Folder access and recovery

- **Lost destination.** Previously, Approve looked available after the folder disappeared, although the final check blocked the move. With Review open, moving the disposable destination away now disables Approve and shows **Reconnect folders**. With a batch open, the same check disabled **Approve 2**. Restoring the folder preserved both selections and the manual deselection.
- **Lost source.** Removing read and search access from a temporary folder hid its preview, blocked approval and left 0 of 5 selected in batch review. Restoring access brought it back. Replacing a watched directory at the same path then reconnecting through the folder picker retired five stale rows. An existing replacement PDF with a reused name only appeared after an explicit scan. Reject left it intact. The original five SHA-256 digests matched.
- **Volume boundary.** A separate APFS disk image supported same-volume approval and Undo. A move to the host volume stopped before subfolder creation. The image was detached after the trials.
- **Interrupted moves.** A disposable worker using the move engine and a persistent SQLite journal was stopped after recording the intended action. In separate trials it was killed before rename, or after rename with a second SQLite writer holding back the final journal update. Reopening reported `failed` then `moved` for the two filing cases and `moved` then `undone` for Undo. In two further post-rename trials the image was detached before reopening. Previously both actions stayed marked for inspection. Now they remain `pending` or `undoing` while offline, then resolve to `moved` or `undone` on remount and polling. All six trials left one copy with the original digest. Recovery never repeated a rename.

Run `Scripts/test.sh --filter 'interruptedFilingWaitsForAccessAndNeverReplays|interruptedMoveRechecksBothPathsOnExplicitReconnect|inaccessibleDestinationExplainsHowToReconnectAndClearsOnReturn|replacementWatchRetiresStaleSuggestionsUntilOptInScan'` for the repeatable local cases. These tests simulate interruptions. The process kills and disk image were separate manual checks.

### Review, keyboard and accessibility

Isolated sandbox builds used their own databases and the native folder picker. Checks covered English and Simplified Chinese, light and dark appearances, and windows from 950 to 1340 points wide. A new watch started empty. The explicit scan reported its folder through the accessibility tree while busy, then reported four additions in Chinese. All 247 Chinese translations were nonempty with matching placeholder counts.

- Arrow keys changed documents. Tab and Shift-Tab moved focus. Sidebar, inspector, Settings, Escape and Return worked on the tested paths. PDF zoom and Fit responded to ⌘+, ⌘− and ⌘0. The full footer was visible on a single-page PDF and the accessibility tree exposed both pages of a longer PDF.
- Review blocked an extension change and kept a valid draft across navigation. A conflicting invoice used an available name. An edited draft and flagged files started unchecked. A batch included one manually selected duplicate. Undo restored three items and skipped the occupied fourth path. After the name was freed, individual Undo succeeded. All eight original paths and digests matched, including the existing invoice.
- In a separate Chinese trial, an unrelated exam was put at the original path after filing an edited lab. The alert directed the user to check Finder and retry Undo. Both files remained intact. Retrying after moving the exam aside restored the lab, and all four original hashes matched.

### Synthetic load and OCR

The 600-PDF test flagged all 300 duplicate pairs, preselected zero files and moved none. In the app, a separate watch with 20 identical images flagged all 20. Removing that watch left the other six queue entries and the image files intact.

An invoice number hidden behind a selectable scanner footer was missed before the fix and read afterwards. A fictional PPTX with eight image parts, seven byte-identical, needed two Vision calls instead of eight. All seven text occurrences remained present. On the same Mac, a release-mode reader probe discarded one warm-up per run, then measured five reads of the same file per version. Median time fell from 535.9 ms to 133.1 ms. First reads in separate cold processes still took 33.6 and 34.5 seconds. This measures a specific repeated-image fixture. The PDF heuristic can still miss scanned regions on pages containing selectable body text.

**Limits.** The disk image and POSIX permission tests leave physical drive removal and macOS privacy permission revocation unverified. These were spot checks of visual contrast, focus and accessibility labels. Full VoiceOver speech, a complete keyboard-only workflow, Increase Contrast, macOS 14 runtime behaviour, Intel hardware and live cloud providers were outside this pass. No Developer ID signing, Apple submission or remote CI run was performed.

## Review and accessibility checks · 27 December 2026

The [batch sheet](docs/images/batch.png) shows the unchecked draft and duplicate. The [Simplified Chinese inspector](docs/images/duplicate-zh.png) shows a competing invoice name and an available alternative.

- **Drafts.** Before the fix, visiting History discarded a lab rename, navigating away lost an unfinished rule and batch review preselected the original lab name. The isolated app now kept both drafts during navigation. Editing `file.pdf` to `Practice Lab.pdf` changed the default batch selection from three files to two. Selecting the lab manually would still use the displayed batch name. Unsaved drafts are in memory only. Replacing or reanalysing a queue entry retires its old draft.
- **Errors.** Before the fix, an occupied name produced both an inline warning and a second alert on approval. The inspector now blocks approval until the destination passes its check. The alternative invoice name cleared the warning. Changing the lab extension to `.txt` showed a specific error in English and Chinese. Regression checks for preselection and distinct extension and subfolder errors failed before the changes and now pass. Run `Scripts/test.sh --filter 'editedReviewIsNotPreselectedUnderItsOriginalName|checkConflictRespectsPendingNamesAndInvalidPaths'`.
- **Windows and access.** Used 950 to 1440 point window widths, light and dark appearances, both languages, empty and partially configured setup, a fresh queue and long names. Arrow keys switched files. Tab and Shift-Tab reached controls and the native focus ring was visible. Checked ⌃⌘S, ⌥⌘I, Escape and Return. The accessibility tree identified the queue, filename, subfolder and individual Undo targets. Duplicate text uses the system foreground with an orange symbol. All 94 sampled literal view labels had Simplified Chinese entries. The 233 translation entries were nonempty and preserved the counts of `%@` and `%lld`.
- **Round trips.** The English run moved and restored two batch files, then filed and restored a duplicate with an unused name. The Chinese run selected a conflicting duplicate alongside two valid files and reported two moved and one skipped. Four documents remained in Review. Undo restored both moved files. In each run all seven original paths and SHA-256 digests matched, including the pre-existing invoice.
- **Limits.** The separate sandbox used fictional data, its own database and preconnected folders. The checks covered selected keyboard paths and visible contrast on macOS 27.3. A complete keyboard-only walkthrough, VoiceOver speech, Increase Contrast, macOS 14 runtime behaviour, live cloud services and new folder permissions remain unverified for this pass.

## Undo checks · 27 December 2026

Before the fix, a leading space, a colon or a joined emoji in the original filename prevented Undo after a successful move. Three regression cases now restore each exact name and its bytes after reopening the database. An intervening file at the original path blocks each restore and keeps its own contents. The move engine also refuses a different name, parent or source file for an existing undo record. New destination names retain the previous restrictions. Run `Scripts/test.sh --filter 'undoRestoresOriginalSpellingAfterReopen|undoOnlyAllowsTheRecordedFileAndDestination'`.

## Native interface checks · 27 December 2026

The review window uses a resizable queue, preview and collapsible inspector, following Apple’s guidance on [split views](https://developer.apple.com/design/human-interface-guidelines/split-views), [sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars) and [toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars). The [Settings](https://developer.apple.com/design/human-interface-guidelines/settings) window and sidebar share one language preference. The build previously recorded 14.0 as both the SDK and deployment target. With the installed SDK linked explicitly, `xcrun vtool -show-build` confirmed SDK 27.0 and minimum macOS 14.0 in both executables.

- **Interface.** An isolated, sandboxed build used the production views with fictional documents and its own database. Checks covered setup, empty states, narrow and standard windows, English, Simplified Chinese, light and dark appearance, PDF zoom and Fit, image and Word previews, Settings (⌘,), saving a rule (⌘S) and hiding and reopening the inspector (⌥⌘I) with an edited filename. Local before and after captures are in `dist/Interface`. They show the same fictional lab at the same window size.
- **File safety.** After approving an edited lab name, the tester saw four of seven remaining files selected by default. The tester added one conflicting duplicate and approved the batch. DocFlow moved the four eligible files and left three in Review. Batch undo restored four files, individual undo restored the lab and rejecting a duplicate left its file in place. All nine original paths and SHA-256 digests matched, including the occupied destination. The GUI run preceded the separate undo fix above, which was tested through the workspace and move engine.
- **Language.** A static check found Simplified Chinese translations for all 92 literal labels sampled from the views. All 224 translation entries were nonempty and preserved the counts of `%@` and `%lld` placeholders.
- **Limits.** This run bypassed the system folder chooser. A simulated provider showed the download prompt without fetching a file. The redesign was exercised on macOS 27.3 only. macOS 14 runtime behaviour, a full VoiceOver session, permission revocation, physical external drives and live cloud services remain unverified. The app is signed for local testing only.

## Optimisation checks · 27 December 2026

- **Unfinished downloads.** Run `Scripts/test.sh --filter pendingDownload` for seven tests covering preview and rule reads, retry, simulated provider access, batch review, alternative names, late changes before rename, undo and a 255-byte filename. One test adds a `.part` file after a PDF enters the queue. Preview and text rules previously read that PDF. Both now wait until the marker clears, and the move history stays empty. The checks recognise matching `.part`, `.crdownload` and `.download` siblings. Other tools can use different names or start writing after the last check.
- **File safety.** A pending confirmation now expires if an existing subfolder is removed or replaced, or if a previously missing subfolder appears. Rescanning reconciles removed and renamed files within the selected watch. Intake hashes the same bytes it passes to the reader. Tests exercised a multi-chunk file, a replacement with identical bytes and a sparse file just over the 100 MiB extraction limit. Approval and undo independently verify the file again.
- **Review.** An isolated sandboxed test build loaded fictional files from its own container. The fixture bypassed the folder chooser and used the production views. English and Simplified Chinese both showed the occupied invoice path, offered an unused name and preserved the edit when switching matches. The batch selected only the lab. Manual duplicate selection worked. After approval and undo of the lab, all five originals matched byte for byte. A second individual move and undo showed the restored filename in both languages.
- **Throughput.** Run `Scripts/test.sh --filter bulkScanAndUnchangedRescan`. The fixture contains 600 small text PDFs in 300 identical pairs with 300 competing destinations. The table uses the median of three separate filtered debug test runs before and after each change. It excludes file generation, setup, compilation, the polling interval and UI drawing. The batch row measures only competing names, which can be resolved in memory. A batch of distinct paths also requires filesystem checks.

| Operation | Before | After |
| --- | ---: | ---: |
| First scan | 611.0 ms | 254.3 ms |
| Unchanged rescan | 69.3 ms | 8.7 ms |
| Checking competing names in the batch preview | 193.0 ms | 3.0 ms |

All 600 files were flagged as duplicates. Rescanning preserved the queue, no file was preselected, and the benchmark recorded no moves. These timings describe this fictional workload on one Mac.

## Earlier acceptance evidence (v0.1)

| Milestone | Verified locally | Limits |
| --- | --- | --- |
| 1 · Safe moves | Rename and restore preserve bytes. Stale reviews, reused names, replaced files or parents, invalid paths, link redirects and cross-volume moves stop before rename. Recovery passed after forced process termination before and after both rename operations. | A physical drive disconnect during a rename was not tested. |
| 2 · Native review | Launched the app and exercised an isolated ad-hoc signed copy with a separate sandbox identifier. Chose folders through macOS, inspected the PDF, edited the suggested lab name, approved, hit a pre-existing invoice conflict, rejected it, quit, reopened and undid the lab move. All three original hashes matched. | The menu bar item is implemented. Opening a closed window from that item, system permission denial and OS-level revocation were not exercised. No Developer ID or notarisation. |
| 3 · Monitoring | Tested independent depths, a later opt-in scan, paused downloads, restarts, parent and child overlap, different content under the same name, a disconnected watch and suppression of moves and undo. The running GUI detected a fresh duplicate and excluded it from batch approval by default. | The live iCloud Drive test used an unshared folder. Unknown and shared locations were simulated. |
| 4 · Reading | PDFKit and real Vision OCR read text, scanned and mixed PDFs with a numbered scanned page, PNG, JPEG and HEIC. The HEIF extension was exercised with HEIC bytes. Both Open XML fixtures included two original images linked from the document and cropped using source rectangles. The parser recovered the cropped code and the later image. Locked, blank and broken inputs produced review errors. | Fixtures are synthetic. Third-party Office applications, uncommon image codecs, encrypted Office files and every possible document layout were not tested. |
| 5 · Suggestions | All five primary labels, filename and text evidence, all/any conditions, priority reversal, alternatives and waiting for cloud consent were tested. A synthetic private marker was absent from the SQLite file after analysis. | The rules are deterministic and English-oriented. The benchmark below is a small controlled exercise. |
| 6 · Batches | The 20-file case moved 19 and kept one conflict pending. Undo restored 18 and required confirmation for the edited item. Its latest bytes survived confirmation. Two competing proposals were held. The app also completed and undid a manually selected duplicate. | Provider warnings were simulated. A file replaced by an editor doing an atomic save stays blocked when identity cannot be verified. |
| 7 · Evaluation | Reproducible fictional generator, measurements, demo and local privacy review. | No timed human comparison or signed distribution release. The demo renders verified test outcomes without capturing the desktop. |

The safety review found and fixed a Swift access conflict when disconnecting or changing depth, stale versions surviving a scan, approvals surviving a rule change and undo accepting a different folder at a reused path. It also improved handling of partially downloaded files, older files modified in place and missing optional iCloud keys. Reviewing the native window exposed overlapping controls and an inaccessible Undo button. Both controls were reworked.

## Evaluation with 90 synthetic documents

Run `Scripts/test.sh --filter fictionalBenchmark`. [Benchmark.swift](Tests/DocFlowCoreTests/Benchmark.swift) defines the expected labels before invoking the engine. [Fixtures.swift](Tests/DocFlowCoreTests/Fixtures.swift) creates the files under a temporary folder. Both workflows check that all 90 content hashes are distinct and the move journal stays empty. Duplicates and damaged files have separate tests.

There were 15 samples in each of six groups. The first five per group were used for warm-up and excluded from scoring. The remaining 60 included 50 supported and 10 unrelated documents. The configured run used five text rules for alternative labels such as “Practical” and “Professional profile”. They were designed alongside the synthetic generator. These results measure this fixture set and provide no independent estimate of performance on a real Downloads folder.

| Measure | Built-in | Configured |
| --- | ---: | ---: |
| Lectures | 9/10 | 10/10 |
| Labs | 9/10 | 10/10 |
| Exams | 9/10 | 10/10 |
| Invoices | 9/10 | 10/10 |
| CVs | 9/10 | 10/10 |
| Correct first category | 45/50 | 50/50 |
| Missed suggestions | 5/50 | 0/50 |
| Wrong category on supported files | 0/50 | 0/50 |
| False matches on unrelated files | 0/10 | 0/10 |
| Exact expected filename and destination | 45/50 | 45/50 |
| Paths differing from the reference | 5/50 | 5/50 |
| Excluded by default review flags, before target checks | 17/50 | 12/50 |
| Correct paths with no competing correct proposal | 40/50 | 40/50 |

**Change since v0.2.0.** Exact paths recovered from 33 to 45 and unique correct paths from 28 to 40. The twelve differences were lecture, lab, exam and invoice filenames ending in `-sample6`, `-sample9` or `-sample12`. For example, the proposed name for `COMP4106-Lab-7-sample6.docx` is now `COMP4106 – Lab 7.docx`. All twelve require manual selection because the suffix might matter. Five correct CV paths still compete for two names. No benchmark documents were moved, and no human time saving was measured.

### Local processing time

The table reports median and nearest-rank 95th percentile in milliseconds from initiating local intake to a saved queue suggestion in the v0.2.1 clean run. It includes hashing, extraction, matching, duplicate checks and SQLite persistence. It excludes fixture generation, filesystem delivery, the stability wait, screen drawing, user actions and downloads. Each engine ran on the same input and the order alternated by group of six. At these small sample sizes, p95 is the slowest observation in each row.

| Workload | Files per run | Built-in median / p95 | Configured median / p95 |
| --- | ---: | ---: | ---: |
| PDF text | 12 | 2.4 / 3.2 | 2.4 / 2.9 |
| DOCX text | 12 | 2.6 / 2.9 | 2.5 / 3.2 |
| PPTX text | 6 | 2.1 / 2.1 | 2.4 / 2.6 |
| PPTX with image OCR | 6 | 103.4 / 120.3 | 81.4 / 99.3 |
| Scanned PDF | 6 | 95.0 / 121.3 | 99.8 / 133.6 |
| PNG | 6 | 106.5 / 220.9 | 88.4 / 132.0 |
| JPEG | 6 | 87.4 / 112.4 | 83.5 / 112.6 |
| HEIC | 6 | 99.4 / 131.2 | 113.4 / 181.5 |

## Release checks

These local checks ran on 29 December 2026 for version 0.1.0. The cloud, volume and interruption probes ran against DocFlowCore in separate processes. The interface trial used a sandboxed copy of the app with its own bundle identifier and database.

### iCloud Drive

The test created two fictional PDFs in a temporary, unshared iCloud Drive folder. Both were readable locally. After upload and eviction, a fresh scan and two polls left both online with no content hashes. Authorising one download produced one suggestion and no move. The other document stayed online through the move and undo. Moving the selected PDF out of iCloud and restoring it each required separate confirmation. Both files matched the originals before cleanup.

The first trial exposed two problems. iCloud rounded timestamps during download, causing a valid selection to fail. A separate test showed that an edit during a fetch could be analysed under the earlier consent. DocFlow now holds the selected file open for metadata checks and compares device, inode, size, creation time and modification time. Only an online-to-local transition allows timestamp differences below one microsecond within the same second. Move and undo still require exact checks.

On the successful repeat, one download took about 0.85 s and the saved suggestion was ready after 0.87 s from the same start. These figures include probe overhead and exclude window rendering. Run `Scripts/test.sh --filter 'downloadConsentDoesNotFollowEditsOrReplacements|cloudTimestampRoundingAppliesOnlyDuringDownload|consentGatesAllReadsForEachCloudItem'` to exercise the local regressions without contacting iCloud.

### Storage, permissions and interruption

- **Second volume.** Two folders on a mounted APFS disk image supported approval and undo with identical bytes. A proposal crossing from the image to the host volume stopped before creating a subfolder. After a forced quit just after a rename, the image was detached before recovery. Both folders showed as offline. Before the [30 December recovery fix](#folder-access-and-recovery), reattaching the image revealed one intact copy and an action marked for inspection. Recovery did not retry the move.
- **Permissions.** Removing POSIX access to a temporary inbox blocked a pending approval with no move or history entry. The other watch processed a new document. Restoring access brought the first watch back online. Run `Scripts/test.sh --filter lostFolderAccessBlocksApprovalWhileOtherWatchContinues` as a non-root user. In the app, removing one watch also left the other usable.
- **Interruptions.** A test worker stopped after writing its journal entry. Killing it before or after the rename left one copy with the original SHA-256 digest in all four move and undo cases. The recovered states were `failed` and `moved` for filing, then `moved` and `undone` for undo. In four further trials, a competing edit or newly occupied destination blocked the action without losing either file. A separate writer can still race the final source check.

### Finder comparison

Both methods filed the same two sets of three invoices. All 12 output paths and SHA-256 digests matched, and all four inboxes were empty. Each DocFlow round included a scan, one edited name approved individually and a batch of two. Finder used three individual renames and a move between prepared tabs.

| Automated UI time | Set 1 | Set 2 | Total |
| --- | ---: | ---: | ---: |
| Finder | 7.830 s | 7.646 s | 15.476 s |
| DocFlow | 4.215 s | 5.071 s | 9.286 s |

**No people took part in this trial.** The totals sum input commands and their accessibility readbacks, including automation overhead. They exclude setup, pauses between commands and the final hash comparison. Interrupted Finder attempts were discarded and repeated after resetting and verifying the input files. These numbers cannot establish a human time saving.

For a human trial, run `swift Scripts/finder-trial.swift` with a fresh DocFlow setup. Use only the generated folders and wait for each start prompt before scanning or filing. The order is Finder then DocFlow for set 1, reversed for set 2. The timer includes review and corrections. The script checks the complete trial folder before each round and on completion. Disconnect the temporary folders afterwards. Report participant count and per-method totals with any time-saving claim.

### Distribution signing

`Scripts/notarize.sh --check` built a clean temporary copy, applied an ad-hoc signature with hardened runtime and verified a fresh extraction of the ZIP. The local development executable and ZIP had identical hashes before and after the check. No app was submitted.

An isolated script test used stand-ins for the signing identity and Apple services. Missing credentials, a rejected submission, an invalid ticket and a failed distribution check all stopped the script. A simulated acceptance produced a test ZIP and a repeat refused to overwrite it. These simulations verified script behaviour only.

For an authorised release, use a **Developer ID Application** identity and a preconfigured `notarytool` Keychain profile. Set `DOCFLOW_SIGN_IDENTITY` to the uppercase certificate fingerprint shown by `security find-identity -v -p codesigning` and `DOCFLOW_NOTARY_PROFILE` to the profile name. Keep credentials out of the repository. Only `Scripts/notarize.sh --submit` sends the signed archive to [Apple’s notary service](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). The script waits for acceptance, staples the ticket to the app, repackages it, then checks the extracted signature, ticket and distribution policy before saving `dist/DocFlow-0.2.1-notarized.zip`.

### Outstanding release checks

- Repeat the storage checks on a disposable physical drive and test revocation in macOS Privacy & Security. No physical external drive was connected and system settings were left unchanged.
- Test authorised shared-folder transitions and other providers. Unrecognised sync services and nonstandard sharing can escape detection. Repeat the sandbox timing trial with mixed OCR workloads and provider-backed files.
- Run the matched trial with people before claiming time savings.
- A Developer ID Application certificate was unavailable. Complete signing, notarisation, stapling and distribution checks before shipping a binary. Repeat the privacy review outside synced storage and exclude private paths, bookmarks, documents, databases and raw logs.
