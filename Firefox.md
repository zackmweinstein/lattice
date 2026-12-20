# Save to Lattice for Firefox

## Set up

1. Open **Lattice.app** from its intended location on your Mac. It registers a small helper with Firefox. If you move the app, reopen it or choose **Connect Firefox**.
2. In Firefox 140 or later, open `about:debugging#/runtime/this-firefox`. Click **Load Temporary Add-on** and choose **Lattice-Firefox.zip** or `Firefox/manifest.json`.
3. Open the Extensions menu and pin **Save to Lattice** to the toolbar.

[Temporary installation](https://extensionworkshop.com/documentation/develop/temporary-installation-in-firefox/) lasts until you quit Firefox. To keep it installed across restarts, submit **Lattice-Firefox.zip** for [Mozilla signing](https://extensionworkshop.com/documentation/publish/signing-and-distribution-overview/) via the [Developer Hub](https://addons.mozilla.org/developers/). Choose **On your own** for an unlisted add-on. Once approved, install the signed `.xpi` from the Developer Hub. Keep the ID `capture@lattice.local` unchanged so the Mac helper recognizes the extension.

## Save a paper

Click the stacked blue layers on an arXiv abstract or APS journal article. The popup reports whether Lattice added, updated, or already had the paper. The toolbar badge shows ✓ or !. On failure, try the article’s abstract page. The extension can also use standard citation metadata on other journal pages.

To check both paths, save [Hasan and Kane on arXiv](https://arxiv.org/abs/1002.3895) and then [the APS publication](https://journals.aps.org/rmp/abstract/10.1103/RevModPhys.82.3045). When the DOI is available, the same entry should be selected both times. Double-click to open the journal or right-click to open arXiv.

## How the lookup works

- The add-on reads the active tab when you click it. For an arXiv PDF or HTML rendering, it requests the public abstract on arxiv.org using the paper ID. An APS PDF link with a DOI can work directly through Crossref.
- On arXiv it checks the related DOI against [Crossref](https://www.crossref.org/documentation/retrieve-metadata/rest-api/). Without that DOI, it searches by title and first author and requires a matching normalized title and first author surname. This can miss publications with changed titles or author order. On other journals it uses Crossref by DOI if core details are missing.
- The Crossref request times out after 1.6 seconds. If it fails, Lattice saves available page details when possible. Click again later to fill in missing information.
- After a save with an arXiv ID, journal and DOI, the Mac app also checks the DOI with Crossref in the background. It can update the saved title and author order to match the published version. To refresh an older record, right-click it in Lattice and choose **Check for publication**.
- The add-on sends the citation and link to the local Mac app through [Firefox native messaging](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_messaging). The helper runs once per save. The add-on has no history permission, analytics, account, or PDF storage.

To run the offline fixture tests with Node 20 or later, use `node --test Tests/Firefox/*.test.js` from the Lattice source directory.
