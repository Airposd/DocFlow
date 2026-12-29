# Local verification report

This is a development build for macOS 14 or newer. All document tests used disposable fictional inputs. The [release checks](#release-checks) distinguish live services, simulated conditions and tests that still need equipment or credentials.

## Reproduction

Test machine — Apple M3, macOS 27.3, arm64, Apple Swift 6.4, Command Line Tools, macOS 27 SDK. No full Xcode installation or external packages were used. The installed tools lacked the SwiftData macro implementation, so the app uses the system SQLite library. The scripts supply the local Swift Testing macro search path when needed.

| Check | Observed result |
| --- | --- |
| `Scripts/test.sh --no-parallel` | 59 tests passed with no failures, including seven unfinished download checks. |
| `Scripts/build.sh` | Release compilation and local ad-hoc signing passed. The script strips local debug paths before signing. |
| `codesign --verify --strict --verbose=2` | Passed for the staged bundle and a new extraction of each ZIP. Ordinary verification also passed for the loose app under Documents. |
| `Scripts/demo.sh` | The two renders had identical SHA-256 digests. The five frames show a lab edit, approval, blocked invoice and verified restore after reopening the database. |
| `plutil -lint` and `bash -n` | The app property list, entitlements, localisations and four shell scripts passed. |

The repeat run used a clean source archive and a separate build directory. The Command Line Tools linker issued missing search-path warnings for optional developer library and framework directories. Compilation, linking and test execution still succeeded.

The packaging script checks the executable for home and temporary build paths. The repository excludes build products, databases and raw logs. The three [screenshots](docs/images) show only fictional files in an isolated app. Removing capture metadata left the decoded pixels unchanged. The [walkthrough](docs/images/walkthrough.gif) uses synthetic filenames and outcomes from the integration test.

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

## Acceptance evidence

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
| Paths requiring correction against the reference | 5/50 | 5/50 |
| Excluded by default review flags, before target checks | 5/50 | 0/50 |
| Correct paths with no competing correct proposal | 40/50 | 40/50 |

The earlier classifier mistook an unrelated how-to document for an invoice. A numbered invoice or a heading now carries more weight than an incidental mention. Generic filenames such as `slides.pptx` also allow a numbered document heading to supply the lecture number. Five otherwise correct CV proposals competed for two names. These counts describe proposed outcomes. No benchmark documents were moved.

### Local processing time

The table reports median and nearest-rank 95th percentile in milliseconds from initiating local intake to a saved queue suggestion in the original evaluation run. It includes hashing, extraction, matching, duplicate checks and SQLite persistence. It excludes fixture generation, the four-second polling interval, the stability wait, screen drawing, user actions and downloads. Each engine ran on the same input and the order alternated by group of six. At these small sample sizes, p95 is the slowest observation in each row.

| Workload | Files per run | Built-in median / p95 | Configured median / p95 |
| --- | ---: | ---: | ---: |
| PDF text | 12 | 2.1 / 3.4 | 2.0 / 3.3 |
| DOCX text | 12 | 2.2 / 2.5 | 2.1 / 2.8 |
| PPTX text | 6 | 1.7 / 2.4 | 1.8 / 2.3 |
| PPTX with image OCR | 6 | 72.3 / 93.4 | 75.9 / 93.9 |
| Scanned PDF | 6 | 76.8 / 87.7 | 86.6 / 92.4 |
| PNG | 6 | 71.3 / 78.7 | 71.6 / 77.9 |
| JPEG | 6 | 71.2 / 86.5 | 77.9 / 83.7 |
| HEIC | 6 | 96.2 / 103.3 | 91.9 / 94.5 |

## Release checks

These local checks ran on 29 December 2026 for version 0.1.0. The cloud, volume and interruption probes ran against DocFlowCore in separate processes. The interface trial used a sandboxed copy of the app with its own bundle identifier and database.

### iCloud Drive

The test created two fictional PDFs in a temporary, unshared iCloud Drive folder. Both were readable locally. After upload and eviction, a fresh scan and two polls left both online with no content hashes. Authorising one download produced one suggestion and no move. The other document stayed online through the move and undo. Moving the selected PDF out of iCloud and restoring it each required separate confirmation. Both files matched the originals before cleanup.

The first trial exposed two problems. iCloud rounded timestamps during download, causing a valid selection to fail. A separate test showed that an edit during a fetch could be analysed under the earlier consent. DocFlow now holds the selected file open for metadata checks and compares device, inode, size, creation time and modification time. Only an online-to-local transition allows timestamp differences below one microsecond within the same second. Move and undo still require exact checks.

On the successful repeat, one download took about 0.85 s and the saved suggestion was ready after 0.87 s from the same start. These figures include probe overhead and exclude window rendering. Run `Scripts/test.sh --filter 'downloadConsentDoesNotFollowEditsOrReplacements|cloudTimestampRoundingAppliesOnlyDuringDownload|consentGatesAllReadsForEachCloudItem'` to exercise the local regressions without contacting iCloud.

### Storage, permissions and interruption

- **Second volume.** Two folders on a mounted APFS disk image supported approval and undo with identical bytes. A proposal crossing from the image to the host volume stopped before creating a subfolder. After a forced quit just after a rename, the image was detached before recovery. Both folders showed as offline. Reattaching the image revealed one intact copy and an action marked for inspection. Recovery did not retry the move.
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

For an authorised release, use a **Developer ID Application** identity and a preconfigured `notarytool` Keychain profile. Set `DOCFLOW_SIGN_IDENTITY` to the uppercase certificate fingerprint shown by `security find-identity -v -p codesigning` and `DOCFLOW_NOTARY_PROFILE` to the profile name. Keep credentials out of the repository. Only `Scripts/notarize.sh --submit` sends the signed archive to [Apple’s notary service](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). The script waits for acceptance, staples the ticket to the app, repackages it, then checks the extracted signature, ticket and distribution policy before saving `dist/DocFlow-0.1.0-notarized.zip`.

### Outstanding release checks

- Repeat the storage checks on a disposable physical drive and test revocation in macOS Privacy & Security. No physical external drive was connected and system settings were left unchanged.
- Test authorised shared-folder transitions and other providers. Unrecognised sync services and nonstandard sharing can escape detection. Measure time to a visible suggestion in the sandboxed app.
- Run the matched trial with people before claiming time savings.
- A Developer ID Application certificate was unavailable. Complete signing, notarisation, stapling and distribution checks before shipping a binary. Repeat the privacy review outside synced storage and exclude private paths, bookmarks, documents, databases and raw logs.
