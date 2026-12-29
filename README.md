# DocFlow for macOS

[![macOS CI](https://github.com/Airposd/DocFlow/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Airposd/DocFlow/actions/workflows/ci.yml)

DocFlow is a native macOS menu bar app that suggests names and folders for your documents. Preview the file, see why it matched, then edit, approve or reject the suggestion. **Nothing moves until you approve it.**

[Build from source](#build-from-source) · [Watch the demo](#demo) · [Test results](VERIFICATION.md) · [MIT licence](LICENSE)

![DocFlow showing a fictional COMP4128 lab PDF beside the proposed name COMP4128 – Lab 10.pdf and the University/COMP4128/Labs folder](docs/images/review.png)

DocFlow reads PDFs, images, Word documents and PowerPoint slides on your Mac. It uses Apple Vision for OCR and ordered rules for classification. You choose which folders to watch. There is no default access to Downloads.

> **Development preview.** Build locally and try the fictional samples below. The [release checks](VERIFICATION.md#release-checks) cover iCloud Drive, a second APFS volume and interrupted moves. Physical drive testing, macOS privacy revocation and distribution signing remain open.

## Build from source

Use macOS 14 or newer and a Swift toolchain with Swift Testing. The project has no external package dependencies and needs no API keys.

```sh
git clone https://github.com/Airposd/DocFlow.git
cd DocFlow
Scripts/test.sh
Scripts/build.sh
swift Scripts/sample-folders.swift
open dist/DocFlow.app
```

The build script creates a sandboxed, ad-hoc signed app and a ZIP in `dist/`. This build is for local use and has no distribution signature or notarisation. If the window is closed, click the overlapping documents icon in the menu bar and choose **Review documents**.

### Try the sample files

1. The sample script prints a fresh temporary directory. In each folder picker, use **Command-Shift-G** to go there. Choose **Organised** as the central folder and **Inbox** as the watched folder. The initial queue should be empty.
2. Click **Scan existing files** and choose Inbox. Select the COMP4128 lab and inspect its PDF preview. Append “ (Practice)” before the extension and approve. Check the proposed relative path before you approve any change.
3. Select the invoice. DocFlow should warn that its proposed name is taken. Choose **Use “Invoice 3401 (2).pdf”** to edit the draft. Check the new path, then approve the move or choose **Reject** to leave the original in place. A later explicit scan can bring a rejected file back.
4. Quit and reopen DocFlow. Choose **History → Undo** for the lab. The file returns to Inbox at its original name. DocFlow never rolls an edited document back to older bytes. If identity changed during a save, inspect the files in Finder.
5. In **Folders**, remove Inbox and disconnect the central folder when you finish. This stops watching and releases folder access. Prior hashes and history stay local.

## Demo

The lab moves under its edited name. The invoice stays in the inbox because another file already has that name. After the app reopens, Undo restores the lab to its original location.

![Animated walkthrough of reviewing a lab PDF, editing the name, approving the move, blocking an invoice conflict and undoing the move](docs/images/walkthrough.gif)

Run `Scripts/demo.sh` to recreate this 16.5-second animation from the [integration test](Tests/DocFlowCoreTests/DemoTests.swift). The screenshots show the running app with fictional documents.

<details>
<summary>See batch review and duplicate detection in English and Simplified Chinese</summary>

### Batch review

The duplicate and the edited draft start unchecked. Approve an edited name in the individual review to keep your change.

![Batch review with an unchecked duplicate invoice and a lab with an edited filename](docs/images/batch.png)

### Duplicate detection

In Simplified Chinese, the inspector flags the duplicate invoice and offers an available name. You can switch languages in the sidebar or Settings.

![DocFlow in dark mode showing a duplicate invoice and an alternative name in Simplified Chinese](docs/images/duplicate-zh.png)

</details>

## Evaluation

[macOS CI](https://github.com/Airposd/DocFlow/actions/workflows/ci.yml) runs on pushes and pull requests to `main`. It runs the Swift tests serially on an Intel Mac, builds the release app and checks the ad-hoc signatures on the app and a copy extracted from the ZIP. To repeat these checks locally, run `Scripts/test.sh --no-parallel` and `Scripts/build.sh`.

The built-in rules selected the correct category for **45 of 50** supported fictional documents. Five received no suggestion. None of the ten unrelated documents matched. These results describe a controlled test set. See the [benchmark method, timings and remaining checks](VERIFICATION.md#evaluation-with-90-synthetic-documents).

To compare Finder and DocFlow yourself, run `swift Scripts/finder-trial.swift` in Terminal with an empty DocFlow setup. The script generates matching fictional invoices in separate temporary folders, times four rounds and checks every filename and file's contents. You review and move the files yourself.

To check the release package locally, run `Scripts/notarize.sh --check`. It builds and verifies a separate ad-hoc signed copy with hardened runtime enabled. It leaves your local app untouched and sends nothing to Apple. See [distribution signing](VERIFICATION.md#distribution-signing) for the separate submission step.

## Using the queue

- Open **Settings** with **⌘,** or the gear at the bottom of the sidebar. The globe menu also switches between **English** and **简体中文**. DocFlow remembers your choice and follows the Mac’s light or dark appearance. Switching languages leaves document contents, custom category names, filenames and paths unchanged.
- In **Review**, select a document to preview it. Use the magnifying glasses or **Fit** for PDFs. Drag the dividers to resize each pane. The toolbar’s inspector button or **⌥⌘I** hides or shows the suggestion and approval controls. **⌃⌘S** toggles the sidebar.
- Edits to filenames, subfolders and unsaved rules stay in memory when you switch screens or documents. Save rules before quitting. A new review of a changed document or a recalculation after saving rules replaces its previous draft.
- **Approve** stays disabled while DocFlow checks a destination or shows a blocking error. Correct the filename or subfolder, use an available name, or choose **Check again** if the conflict was resolved elsewhere.
- Check the proposed filename, subfolder and destination. Expand **Full paths** to compare the complete source and destination before approving. **Reject** leaves the file where it is. Neither choosing another match nor applying an available filename moves a file.
- **Folders** supports several sources and a single destination. Each watch starts at the top level. Including subfolders takes a fresh baseline for the newly covered folders. While running, DocFlow compares metadata about every four seconds and waits for two equal observations. Restarting resumes the saved comparison. Explicit scans process the current eligible files immediately.
- **Cloud files** lists known online files and files whose availability is unknown. Only the selected file can be fetched using **Download and analyse**. This gives no permission to move it. Directory listings can fetch metadata. A change to sharing, cloud status or an unknown location requires a separate confirmation. Provider detection has limits, described in the verification report.
- **Rules** supports all or any conditions on filename, extension, source path and document text. The arrow buttons set priority, and **Save rules** (**⌘S**) recalculates local suggestions. DocFlow trims whitespace around pasted rule fields. The first match supplies the category and subfolder. The built-in rules suggest the name. **Other matches** identifies each suggestion as **Your rule** or **Built-in**. Switching matches preserves an edited filename.
- To give the sample lab a custom category, add a rule named **University / Databases**, set the subfolder to `University/COMP4128/Labs`, and require a filename containing `COMP4128` plus a file type equal to `pdf`.
- **Review batch** checks the listed destinations before selecting files. Edited drafts, duplicates, uncertain suggestions, read errors, competing names, occupied destinations and sharing warnings start unchecked. Selecting an edited file manually uses the original suggestion shown in the batch. To use your edit, approve it in **Review**. DocFlow checks every selected move again at approval. A conflict leaves that document pending while unrelated moves continue.
- **History** supports individual and batch undo. For an edited file or sharing warning skipped during batch undo, use its individual Undo button to inspect the confirmation. An occupied path, missing file or uncertain identity stops that action. Newly created directories remain after undo.

## Project structure and safeguards

| Component | Responsibility |
| --- | --- |
| [DocFlow](Sources/DocFlow) | SwiftUI scenes, folder picker, queue, local previews, rules and history |
| [Workspace](Sources/DocFlowCore/Workspace.swift) and [Watch](Sources/DocFlowCore/Watch.swift) | Security-scoped folder bookmarks, metadata snapshots, settling, consent and duplicate handling |
| [Reader](Sources/DocFlowCore/Reader.swift) and [Office](Sources/DocFlowCore/Office.swift) | PDFKit, Vision, ImageIO and in-memory Open XML parts using system libarchive |
| [Classifier](Sources/DocFlowCore/Classifier.swift) | Deterministic suggestions and ordered user rules |
| [Moves](Sources/DocFlowCore/Moves.swift) and [Batch](Sources/DocFlowCore/Batch.swift) | Version checks, exclusive same-volume rename, action journal, interrupted operations and undo |
| [Tests](Tests/DocFlowCoreTests) | Disposable integration tests, synthetic files and evaluation |

SQLite stores paths, folder bookmarks, metadata snapshots, SHA-256 hashes of processed files, rules, suggestions and the action journal in the app's sandbox under Application Support/DocFlow. Treat that database as private. Raw document text, preview bytes and OCR output stay in memory. Suggested names and reasons can contain derived IDs such as an invoice number. The app requests no network entitlement and includes no external AI service. Cloud providers can sync changes made inside their folders.

Supported inputs are PDF, PNG, JPEG, HEIC/HEIF, DOCX and PPTX. The reader applies OCR to PDF pages with fewer than twelve letters, standalone images and each Office media part. Cropped-out text in the stored original can appear in an Office preview. It ignores external relationships. Unsupported media and unreadable documents receive review warnings. Processing limits include 100 MiB per document for extraction and previews, 500 PDF pages, 256 Office images and 200 MB of selected uncompressed Office parts. Hashing streams the local file separately. Hidden files, symlinks, packages, zero-byte local files and recognised download fragments are excluded from monitoring.

DocFlow skips a document while a matching `.part`, `.crdownload` or `.download` item exists, including when reopening a preview or reapplying rules. It checks both names again before moving or restoring the file. For example, `Lab.pdf.part` reserves `Lab.pdf`. Wait for the download to finish or choose another destination name in Review.

Moves use directory descriptors, link checks, file identity, modification metadata, SHA-256 and an exclusive rename. DocFlow stops if a destination subfolder is replaced, disappears or appears while a confirmation is open. There is no copy-and-delete fallback. A SQLite journal entry precedes each rename. Recovery compares both paths and marks ambiguous actions for inspection without retrying the rename. Keep backups and initially test with copies.

## Licence

DocFlow is available under the [MIT License](LICENSE).
