# Lattice user guide

See the [installation instructions](README.md#installation) to get started. Keep one active copy of Lattice so Firefox has a consistent path to its helper.

## Start a library

- Choose **Import BibTeX** or drag a UTF-8 `.bib` file into the window. For Zotero, export a library or collection in BibTeX format. Skip file attachments. The file carries citation metadata and keys. Zotero's folder hierarchy and standalone notes are not part of a standard BibTeX export.
- For one reference, choose **Add → New reference** or **Add → Paste BibTeX**. If a folder is selected, Lattice adds imported entries to that folder.
- File and clipboard imports skip entries missing a title or an author, including note-only footnotes. Lattice keeps `@misc` entries that have both fields and shows a skipped count in the status bar.
- Choose **Lattice → Connect Firefox** for the add-on ZIP and instructions. The [Firefox guide](Firefox.md) covers temporary installation, permanent signing and what gets sent to Crossref.
- Use the left and right pane icons to show or hide folders and details independently. The app remembers both choices. Hover over a clipped title or author list to see the full text.

## Find and organize papers

Click a reference to see its metadata, abstract and autosaved notes. Choose **Edit** to change its metadata. Double-click or press Return to open the DOI, saved URL or arXiv page, in that order. Where both versions are available, right-click the reference to open arXiv directly.

Use the plus next to **Folders** to create a folder. Right-click a folder for subfolders, rename, export or deletion. Drag one or more references onto a folder to add them. Right-click references and use **Folders** to check or uncheck memberships. A parent folder includes its descendants and counts each paper once. Deleting a folder preserves the references. Deleting a reference from the library removes it from all folders and deletes its notes.

Lattice checks DOI and arXiv IDs on every import. It can also match normalized titles and authors when identifiers are missing. An import fills gaps and can upgrade a preprint with published citation data. It preserves notes, folder memberships and existing keys. A Firefox save selects the paper and clears any search that would hide it.

The list abbreviates given and middle names to initials. The details panel shows names in reading order, shortening a long byline with “et al.” after three lines. Use **Edit** for the complete author list. Enter ambiguous multiword surnames in surname-first form, for example `García Márquez, Gabriel`.

The list and Details show the month and year when available. For preprints missing a month, Lattice uses the announcement month from the [arXiv identifier](https://info.arxiv.org/help/arxiv_identifier.html) if it agrees with the saved year. This fallback affects only display and sorting. Published articles with an unknown month show the year alone. Choose **Sort by publication date** for newest first, with year-only entries after dated papers from the same year. **Sort by date added** follows the order in which you saved papers.

The list and search hide BibTeX capitalization braces, so a title containing `{Q}uantum {Hall}` is searchable as `Quantum Hall`. Titles in the list show inline math. Hover over a title to see the underlying formula. The title and abstract in Details display common LaTeX notation such as Greek letters, subscripts, superscripts, inline fractions, and simple math alphabets. Unsupported commands remain visible as text. Editing and exporting retain the source notation.

## Copy and export

Use Command-click or Shift-click to select several papers. Press **⌘C** in the list to copy all their BibTeX entries. Standard text copying still works while editing. Right-click a folder and choose **Export folder** to write the complete folder to a `.bib` file, including subfolders. The export button also supports the current selection and the entire library.

Lattice protects the entire title on export, for example `title = {{Quantum Hall effect in graphene}}`. This preserves the supplied capitalization, including any title case, without guessing which words are proper names or changing the braces in TeX commands and equations.

In **BibTeX settings**, select the fields to include. Notes and abstracts are off by default. Edit the citation key pattern or click tokens to insert them. For example, `{author}_{year}` produces `Smith_2025`. The default pattern uses the first author's surname, year and first significant title word. The other tokens, `{journal}` and `{authors}`, use journal initials and authors' surname initials. Clear **Keep imported and manually assigned keys** to apply the pattern to every entry. Lattice disambiguates collisions across the library with letter suffixes. To pin a key used in an existing manuscript, enter it in **Edit** and keep the checkbox enabled.

| Shortcut | Action |
| --- | --- |
| ⌘C / ⌘V | Copy / import BibTeX in the list |
| ⌘I / ⇧⌘E | Import / export the selection |
| ⌘N / ⇧⌘N | New reference / new folder |
| ⌘E | Edit the selected reference |
| ⌘F | Search titles, authors, years, journals, DOIs, arXiv IDs and keys |
| ⌘1 | Return to All References |
| ⌥⌘S / ⌥⌘I | Toggle folders / details |
| ⌘, | BibTeX settings |

### Journal and preprint conventions

For published papers, imports and repeat saves try to abbreviate the journal with local [ISO 4 title-word rules](https://www.issn.org/understanding-the-issn/standardization/). These cover APS titles and common physics journals. Unrecognized titles stay as supplied. Existing references keep their saved journal name until reimported or edited.

Preprints with an arXiv identifier and no published journal export as `@article` with a journal such as `arXiv:2603.24342` and a link to the abstract. This applies to previously saved `@misc` records too. **Include URL for arXiv preprints** controls that link independently of **Other URLs**. The arXiv / eprint and archive prefix options apply to published versions with a preprint. Your citation key settings still apply.

When you import or paste BibTeX, Lattice saves the papers locally first, then checks arXiv preprints for published versions in the background. It sends arXiv IDs to [arXiv](https://info.arxiv.org/help/api/user-manual.html) to find journal DOIs and looks up those DOIs in [Crossref](https://www.crossref.org/documentation/retrieve-metadata/rest-api/). If no journal DOI is available, it searches Crossref with the title and first author's surname and requires a single matching journal article among the top three results. Notes and folders stay on your Mac.

The status bar shows progress. A match updates journal details, the title and the ordered author list. Lattice keeps the arXiv link, notes, folders and pinned citation key. It keeps existing fields if the journal returns an incomplete byline or a title with unsupported math markup. Offline or uncertain matches leave the preprint as it was. Quitting stops pending checks.

To refresh older imports, select one or more preprints or previously matched papers with an arXiv ID and journal DOI, right-click, and choose **Check for publication**. Lattice uses a saved DOI to check for changed titles and authors, even when the journal article has a different name. For Firefox saves with both identifiers and a journal, the app verifies the byline and title in the background through Crossref. No add-on update is required.

## Storage and backup

The library is local to this account at `~/Library/Application Support/Lattice/Library.sqlite`. Quit the app and pause Firefox saves before copying the entire Lattice support folder for backup. A formatted BibTeX export leaves out folders and unchecked fields. The parser covers common article fields and a subset of other publication metadata. It ignores attachments, unsupported fields and custom styles. Keep your original exports.

Lattice uses AppKit and the system SQLite library. It stores no PDFs, runs no web server and uses no periodic library polling. The add-on starts a short-lived process per save. Launching Lattice registers its path in `~/Library/Application Support/Mozilla/NativeMessagingHosts/org.lattice.citations.json`. Reopen Lattice after moving it to refresh this registration.

## Build and verify

With Apple's command-line tools installed, run `./build.sh` from this directory. The script builds and locally signs the Mac app, then writes the app and both ZIP files in the parent directory. There are no third-party runtime dependencies. This is a local build without Apple notarization.

Run `./Tests/run.sh` with Swift and Node 22 or later for the storage, formatting, Firefox fixture and UI integration tests. It prints the temporary test directory, screenshots and offscreen physical memory measurements. The optional `Tests/Firefox/smoke.mjs` test uses a disposable Firefox profile. Set `LATTICE_TEST_HOST` to the generated test directory's `Host` executable to exercise the native handoff.
