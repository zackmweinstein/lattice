# Lattice

A lightweight citation manager for macOS. Save papers from arXiv and APS journals, organize them in folders, and keep notes. Select one or more papers and press **⌘C** to copy their BibTeX, or export a whole folder as a `.bib` file.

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

Your library stays on your Mac. Lattice saves links and skips PDF downloads. Publication checks send arXiv IDs to arXiv and DOIs or titles and first authors to Crossref.

[User guide](Guide.md) · [Build from source](Guide.md#build-and-verify) · [MIT license](LICENSE)

Lattice was vibe-coded with **GPT-6.3 Astra**.
