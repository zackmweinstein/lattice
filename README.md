# Lattice

Lattice is a lightweight citation manager for macOS. Keep track of papers, find published versions of preprints, and copy BibTeX with **⌘C**.

## Features

- **Automatic publication checks.** When you save an arXiv preprint from Firefox or import it from a `.bib` file, Lattice looks for a journal version. A match adds the journal and DOI, updates changed titles and author lists, and keeps the arXiv link. Right-click to check again later.
- **One-click saving from Firefox.** Save papers from arXiv, APS journals, and [other journal sites](Firefox.md#save-a-paper) that provide standard citation metadata.
- **Customizable BibTeX.** Choose which fields to include and how to generate citation keys. Copy one or more entries at once, or export a whole folder as a `.bib` file.
- **Duplicate detection.** Import the same paper again to fill in missing details while keeping your notes and folder memberships.
- **A searchable local library.** Organize papers in multiple nested folders, add notes, and read titles and abstracts with basic LaTeX formatting. Lattice saves links and skips PDF downloads.

![Lattice showing a sample library, folders and paper details](Previews/Library.png)

## Installation

Requires **Apple silicon** and **macOS 14 or later**.

1. Download [Lattice.zip](https://github.com/zackmweinstein/lattice/releases/latest/download/Lattice.zip) and unzip it.
2. Move **Lattice.app** to **Applications** and open it.

**macOS security warning** — This build is locally signed and hasn’t been notarized by Apple. If macOS can’t verify the developer, only proceed if you trust the download. After trying to open it, go to **System Settings → Privacy & Security → Open Anyway**. Stop if macOS reports malware or a damaged app. [Apple’s guidance](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac)

## Firefox add-on (optional)

1. Choose **Lattice → Connect Firefox → Show ZIP in Finder**.
2. In Firefox 140 or later, open `about:debugging#/runtime/this-firefox`, click **Load Temporary Add-on**, and select `Lattice-Firefox.zip`.

The add-on is unsigned. [Reload it](Firefox.md) after restarting Firefox.

Your library stays on your Mac. Publication checks send arXiv IDs to arXiv and DOIs or titles and first authors to Crossref.

[User guide](Guide.md) · [Build from source](Guide.md#build-and-verify) · [MIT license](LICENSE)

Lattice was vibe-coded with **GPT-6.3 Astra**.
