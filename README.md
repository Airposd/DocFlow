# DocFlow for macOS

[![macOS CI](https://github.com/Airposd/DocFlow/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Airposd/DocFlow/actions/workflows/ci.yml)

DocFlow is a native Mac app that suggests a filename and folder for each new document. For a download called `comp4128-autumn26-lab10-student.pdf`, it recognises the course and lab number and suggests this path.

**University → COMP4128 → Labs → COMP4128 – Lab 10.pdf**

Review a file from the menu bar or open the full window to organise a folder in batches. **Nothing moves until you approve it.** DocFlow watches only the folders you choose and reads PDFs, images, Word documents and PowerPoint slides locally using PDFKit, Vision OCR and customisable rules.

[Get the v0.2.1 source prerelease](https://github.com/Airposd/DocFlow/releases/tag/v0.2.1) · [Build and try it](#build-from-source) · [Screenshots](#screenshots) · [Test results](VERIFICATION.md)

## Demo

![Quick Organise suggests a lab name. The user adds “Practice”, confirms the move, sees an invoice conflict and chooses Undo to restore the lab.](docs/images/walkthrough.gif)

The lab moves under its edited name. A second file would overwrite an invoice, so DocFlow blocks that move. **Undo** returns the lab to Inbox with its original name and contents.

This 16.5-second walkthrough combines [Quick Organise screenshots](docs/images/quick.png) with results from a [file operation test](Tests/DocFlowCoreTests/DemoTests.swift). All documents are fictional. Run `Scripts/demo.sh` to rebuild the GIF locally.

## Build from source

[v0.2.1](https://github.com/Airposd/DocFlow/releases/tag/v0.2.1) is a **source-only prerelease** for macOS 14 or newer. You need a Swift toolchain with Swift Testing. There are no external package dependencies or API keys.

Download [Source code (zip)](https://github.com/Airposd/DocFlow/archive/refs/tags/v0.2.1.zip), extract it and open Terminal in the extracted folder. Run the following commands there.

```sh
Scripts/test.sh --no-parallel
Scripts/build.sh
swift Scripts/sample-folders.swift
open dist/DocFlow.app
```

The build creates a sandboxed, ad-hoc signed app and a ZIP in `dist/` for local use. This prerelease has no Developer ID signature or Apple notarisation. Start with the samples and keep backups. Moves are limited to the same storage volume.

### Try it with two fictional PDFs

1. The sample script prints a temporary folder path. In **Folders**, click **Choose destination…**. Press **⇧⌘G**, paste the path and choose **Organised**. Use **Add folder…** to watch **Inbox** from the same location.
2. Click **Scan existing files** for Inbox. This step is optional for everyday use. A new watch normally picks up only new or changed documents.
3. Click the overlapping documents icon in the menu bar or press **⇧⌘O** while DocFlow is active. Choose the lab, add ` (Practice)` to **Filename** and check **Destination**. Quick Organise keeps the original extension. Choose **Confirm** to move the lab.
4. Check the invoice. Its proposed name is taken. **Use “Invoice 3401 (2).pdf”** changes the draft and still needs approval. **Reject** leaves the invoice in Inbox.
5. Choose **Undo** next to the lab or reopen the app and use **History → Undo**. Check that the original file is back in Inbox. When finished, remove Inbox and disconnect Organised in **Folders**. This releases folder access. History and hashes stay on your Mac.

## Screenshots

### Review the document and its destination

**Preview** opens your Quick Organise draft in **Review**. Check the PDF, name and folder side by side. Expand **Full paths** to see exactly where the file will go.

![English Review window showing a fictional database lab, the suggested name COMP4128 – Lab 10.pdf and the University/COMP4128/Labs subfolder](docs/images/review.png)

<details>
<summary>See batch approval in English and duplicate detection in Simplified Chinese</summary>

### Check a batch before approving

Only the CV and lecture slides start selected here. The edited lab needs an explicit choice. The duplicate invoice also has a name conflict to resolve in Review.

![Batch review with two of four items selected, an unchecked edited lab and an unchecked duplicate invoice](docs/images/batch.png)

### Spot a duplicate

DocFlow compares file contents with previously processed files, even if their names differ. The warning and the suggested alternative filename describe two separate checks. You can change the interface language in the sidebar or Settings.

![Simplified Chinese Review in dark mode showing an exact duplicate, a filename conflict and an available name for a fictional invoice](docs/images/duplicate-zh.png)

</details>

## Using Quick Organise

- **Edit the filename.** The folder suggestion follows the name. For an unclassified PDF, try `COMP4128 – Lab 10.pdf`, then `COMP4129 – Lecture 8.pdf`. The second name suggests `University/COMP4129/Lectures`.
- **Choose your own folder.** Pick a folder or enter a relative subfolder to keep it fixed through later filename edits. **Use automatic** resumes suggestions. **Keep original** resets just the filename.
- **Decide when to move.** Choose **Confirm** or press Return in a valid filename field. A sharing change requires a separate decision. **Later** or Escape keeps the draft in Review. **Reject** dismisses it. An explicit scan can bring it back.
- **Check uncertain suggestions.** Conflicting numbers in a filename and document, or a shortened name that drops a suffix such as `-copy7`, leave the row unchecked in batch review. Keep the original name if the suffix matters.

DocFlow looks for headings, course codes and document numbers. It favours matching existing subfolders and gives your ordered rules priority. Previewing a suggestion creates no folders.

## Evaluation

[macOS CI](https://github.com/Airposd/DocFlow/actions/workflows/ci.yml) runs on pushes and pull requests to `main`. It runs the Swift tests serially on an Intel Mac, builds the release app and checks the ad-hoc signatures on the app and a copy extracted from the ZIP. To repeat these checks locally, run `Scripts/test.sh --no-parallel` and `Scripts/build.sh`.

The [synthetic benchmark](VERIFICATION.md#evaluation-with-90-synthetic-documents) scored 50 supported documents and 10 unrelated files after 30 warm-up cases. The five custom rules were written for these samples.

| Measure | Built-in rules | With custom rules |
| --- | ---: | ---: |
| Correct category | 45/50 | 50/50 |
| Correct filename and folder | 45/50 | 45/50 |
| False matches on unrelated files | 0/10 | 0/10 |

A separate naming check initially matched 18 of 20 expected results. After fixes for the two misses, all 20 pass as regression cases, including two where DocFlow should make no suggestion. These results describe fictional inputs. They do not establish accuracy on personal files or time saved.

To compare Finder and DocFlow yourself, run `swift Scripts/finder-trial.swift` in Terminal with an empty DocFlow setup. The script generates matching fictional invoices in separate temporary folders, times four rounds and checks every filename and file's contents. You review and move the files yourself.

To check the release package locally, run `Scripts/notarize.sh --check`. It builds and verifies a separate ad-hoc signed copy with hardened runtime enabled. It leaves your local app untouched and sends nothing to Apple. See [distribution signing](VERIFICATION.md#distribution-signing) for the separate submission step.

## Using the queue

<details>
<summary>Keyboard shortcuts, drafts and folder access</summary>

- Open **Settings** with **⌘,** or the gear at the bottom of the sidebar. The globe menu also switches between **English** and **简体中文**. DocFlow remembers your choice and follows the Mac’s light or dark appearance. Switching languages leaves document contents, custom category names, filenames and paths unchanged.
- In **Review**, select a document to preview it. For PDFs, **⌘+** and **⌘−** zoom in and out. **Fit** (**⌘0**) shows the whole page for a one-page PDF and fits the width for longer documents. Drag the dividers to resize each pane. The toolbar’s inspector button or **⌥⌘I** hides or shows the suggestion and approval controls. **⌃⌘S** toggles the sidebar.
- Edits to filenames, subfolders and unsaved rules stay in memory when you switch screens or documents. Save rules before quitting. A new review of a changed document or a recalculation after saving rules replaces its previous draft.
- **Approve** stays disabled while DocFlow checks a destination or shows a blocking error. Correct the filename or subfolder, use an available name, or choose **Check again** if the conflict was resolved elsewhere.
- If the destination goes offline, individual and batch approval pause. Choose **Reconnect folders** to check access. An open batch keeps your selections if the folder comes back. If you reconnect a different watched folder at the same path, DocFlow removes outdated suggestions. Use **Scan existing files** to review the replacement folder’s existing documents.
- Check the proposed filename, subfolder and destination. Expand **Full paths** to compare the complete source and destination before approving. **Reject** leaves the file where it is. Neither choosing another match nor applying an available filename moves a file.
- **Folders** supports several sources and a single destination. Each watch starts at the top level. Including subfolders takes a fresh baseline for the newly covered folders. Filesystem events trigger metadata checks. New documents must be stable across two observations. A fallback check runs about every 30 seconds, or every four seconds when event monitoring or folder access is unavailable. Restarting resumes the saved comparison. Explicit scans process the current eligible files immediately.
- **Cloud files** lists known online files and files whose availability is unknown. Only the selected file can be fetched using **Download and analyse**. This gives no permission to move it. Directory listings can fetch metadata. A change to sharing, cloud status or an unknown location requires a separate confirmation. Provider detection has limits, described in the verification report.

</details>

<details>
<summary>Rules, batch approval and Undo</summary>

- **Rules** supports all or any conditions on filename, extension, source path and document text. The arrow buttons set priority, and **Save rules** (**⌘S**) recalculates local suggestions. DocFlow trims whitespace around pasted rule fields. The first match supplies the category and subfolder. The built-in rules suggest the name. **Other matches** lists categories and their paths. Switching matches preserves an edited filename.
- To give the sample lab a custom category, add a rule named **University / Databases**, set the subfolder to `University/COMP4128/Labs`, and require a filename containing `COMP4128` plus a file type equal to `pdf`.
- **Review batch** checks the listed destinations before selecting files. Edited drafts, duplicates, uncertain suggestions, read errors, competing names, occupied destinations and sharing warnings start unchecked. Select an edited row to use the exact filename and folder shown. Resolve blocking warnings in Review. DocFlow rechecks each selected move at approval and skips stale or conflicting proposals while unrelated moves continue.
- **History** supports individual and batch undo. For an edited file or sharing warning skipped during batch undo, use its individual Undo button to inspect the confirmation. An occupied path, missing file or uncertain identity stops that action. Newly created directories remain after undo.

</details>

## Project structure and safeguards

| Component | Responsibility |
| --- | --- |
| [DocFlow](Sources/DocFlow) | SwiftUI scenes, menu bar popover, folder events, local previews, rules and history |
| [Draft](Sources/DocFlowCore/Draft.swift) | Shared filename and folder edits, live recommendations and validation |
| [Workspace](Sources/DocFlowCore/Workspace.swift) and [Watch](Sources/DocFlowCore/Watch.swift) | Security-scoped folder bookmarks, metadata snapshots, settling, consent and duplicate handling |
| [Reader](Sources/DocFlowCore/Reader.swift) and [Office](Sources/DocFlowCore/Office.swift) | PDFKit, Vision, ImageIO and in-memory Open XML parts using system libarchive |
| [Classifier](Sources/DocFlowCore/Classifier.swift) | Deterministic suggestions and ordered user rules |
| [Moves](Sources/DocFlowCore/Moves.swift) and [Batch](Sources/DocFlowCore/Batch.swift) | Version checks, exclusive same-volume rename, action journal, interrupted operations and undo |
| [Tests](Tests/DocFlowCoreTests) | Disposable integration tests, synthetic files and evaluation |

### Privacy and file safety

SQLite stores paths, folder bookmarks, metadata snapshots, SHA-256 hashes of processed files, rules, suggestions and the action journal in the app's sandbox under Application Support/DocFlow. Treat that database as private. Raw document text, preview bytes and OCR output stay in memory. Suggested names and reasons can contain derived IDs such as an invoice number. The app requests no network entitlement and includes no external AI service. Cloud providers can sync changes made inside their folders.

Supported inputs are PDF, PNG, JPEG, HEIC/HEIF, DOCX and PPTX. DocFlow uses selectable PDF text when possible. A short digital heading can be enough. Pages with no selectable letters still get OCR, as do pages with embedded objects and either sparse text or no selectable letters in the middle 80% of the page. This catches scans with a selectable header or footer.

DocFlow analyses standalone images and the full original images embedded in Office files. Cropped-out text can appear in an Office preview. Identical images reuse successful OCR results in memory within one document. Each image still counts towards the limit. DocFlow ignores external relationships. Unsupported media and unreadable documents receive review warnings. Processing limits include 100 MiB per document for extraction and previews, 500 PDF pages, 256 Office images and 200 MB of selected uncompressed Office parts. Hashing streams the local file separately. Hidden files, symlinks, packages, zero-byte local files and recognised download fragments are excluded from monitoring.

DocFlow skips a document while a matching `.part`, `.crdownload` or `.download` item exists, including when reopening a preview or reapplying rules. It checks both names again before moving or restoring the file. For example, `Lab.pdf.part` reserves `Lab.pdf`. Wait for the download to finish or choose another destination name in Review.

Moves use directory descriptors, link checks, file identity, modification metadata, SHA-256 and an exclusive rename. DocFlow stops if a destination subfolder is replaced, disappears or appears while a confirmation is open. DocFlow never falls back to copying and deleting the source. A SQLite journal entry precedes each rename. If a connected folder is offline after an interruption, recovery waits for access to return. It compares both paths and marks ambiguous actions for inspection without retrying the rename. Keep backups and initially test with copies.

## Licence

DocFlow is available under the [MIT License](LICENSE).
