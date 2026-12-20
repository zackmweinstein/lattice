// Run with Node 20+ using: node --test Tests/Firefox/*.test.js
const test = require("node:test");
const assert = require("node:assert/strict");
const {readFileSync} = require("node:fs");
const {join} = require("node:path");
const vm = require("node:vm");

const read = name => readFileSync(join(__dirname, "../../Firefox", name), "utf8");
const arxiv = "https://arxiv.org/abs/1002.3895v2";
const doi = "10.1103/RevModPhys.82.3045";
const aps = "https://journals.aps.org/rmp/abstract/" + doi;
const preprint = {
  citation_arxiv_id: "1002.3895", citation_title: "Topological Insulators",
  citation_author: ["Hasan, M. Z.", "Kane, C. L."], citation_date: "2010/02/20",
  citation_abstract: "A preprint abstract.", citation_doi: "10.48550/arXiv.1002.3895",
};
const publication = {
  DOI: doi, title: ["Colloquium: Topological insulators"], type: "journal-article",
  "container-title": ["Reviews of Modern Physics"], volume: "82", issue: "4",
  published: {"date-parts": [[2010, 11, 8]]}, page: "3045-3067",
  author: [{family: "Hasan", given: "M. Z."}, {family: "Kane", given: "C. L."}],
};

// Run the actual event listener, extraction and lookup logic against tiny DOM
// fixtures. Each case gets a fresh event page. No Firefox profile or network.
function setup({tags = preprint, related, jref, lookup, host, pdf} = {}) {
  const metadata = Object.entries(tags).flatMap(([name, values]) =>
    [values].flat().map(content => ({name, content})));
  const doc = {
    querySelectorAll: selector => selector.startsWith("head meta") ? metadata : [],
    querySelector(selector) {
      if (selector.startsWith("td.doi") && related) return {getAttribute: () => related};
      if (selector === "td.jref") return {textContent: jref};
    }
  };
  const requests = [], badges = [], messages = [];
  const popupURL = "moz-extension://example/popup.html";
  let listener;
  const context = vm.createContext({
    URL, URLSearchParams, AbortSignal, document: doc,
    DOMParser: class { parseFromString() { return doc; } },
    browser: {
      scripting: {async executeScript({func}) {
        if (pdf) throw new Error("Cannot inject in this tab");
        return [{result: func()}];
      }},
      action: {setBadgeBackgroundColor() {}, setBadgeText: ({text}) => badges.push(text)},
      runtime: {
        getURL: () => popupURL,
        onMessage: {addListener: cb => { listener = cb; }},
        async sendNativeMessage(name, payload) {
          messages.push({name, paper: JSON.parse(JSON.stringify(payload))});
          return host ? host() : {ok: true, title: payload.title, action: "added"};
        },
      },
    },
    async fetch(url, options) {
      requests.push({url, options});
      if (url.startsWith("https://arxiv.org/abs/")) return {ok: true, text: () => "<html>"};
      if (!lookup) throw new Error("offline");
      return {ok: true, json: () => ({message: lookup})};
    },
  });
  for (const file of ["metadata.js", "save.js"]) vm.runInContext(read(file), context);
  const send = (url, sender = popupURL) => listener({save: 7, url}, {url: sender});
  return {send, requests, messages, badges};
}

test("Manifest loads the shipped scripts, popup and icon", () => {
  const manifest = JSON.parse(read("manifest.json"));
  assert.equal(manifest.browser_specific_settings.gecko.id, "capture@lattice.local");
  for (const file of [...manifest.background.scripts, manifest.action.default_icon, manifest.action.default_popup]) {
    assert.ok(read(file));
  }
  assert.equal(manifest.host_permissions.includes("<all_urls>"), false);
});

test("arXiv related DOI finds the version of record despite a changed title", async () => {
  const lookup = {...publication, DOI: doi.toLowerCase(), title: ["<i>Colloquium</i>\n    : Topological insulators"]};
  const {send, messages, requests, badges} = setup({related: "https://doi.org/" + doi, lookup});
  const result = await send(arxiv);
  assert.equal(result.action, "added");
  assert.deepEqual(badges, ["…", "✓"]);
  assert.equal(requests.length, 1);
  assert.equal(requests[0].url, "https://api.crossref.org/works/" + doi);
  assert.equal(requests[0].options.credentials, "omit");
  assert.ok(requests[0].options.signal instanceof AbortSignal);
  const [{name, paper}] = messages;
  assert.equal(name, "org.lattice.citations");
  assert.equal(paper.doi, doi);
  assert.equal(paper.url, "https://doi.org/" + doi);
  assert.equal(paper.arxiv, "1002.3895");
  assert.equal(paper.journal, "Reviews of Modern Physics");
  assert.equal(paper.abstract, preprint.citation_abstract);
  assert.equal(paper.title, publication.title[0]);
  assert.deepEqual(paper.authors, preprint.citation_author);
  assert.equal(paper.number, "4");
  assert.equal(paper.month, "11");
  assert.equal(paper.type, "article");
});

test("arXiv citation_doi is sufficient and non-journal DOIs are ignored", async () => {
  for (const type of ["journal-article", "dataset"]) {
    const {send, messages} = setup({tags: {...preprint, citation_doi: doi}, lookup: {...publication, type}});
    await send(arxiv);
    assert.equal(messages[0].paper.doi, type === "journal-article" ? doi : "");
  }
});

test("title-only search requires a full title and matching author", async () => {
  const same = {...publication, title: ["Topological insulators"]};
  const wrong = {...same, author: [{family: "Other"}]};
  for (const items of [[wrong, publication], [wrong, same]]) {
    const {send, messages, requests} = setup({lookup: {items}});
    await send(arxiv);
    const {paper} = messages[0];
    assert.equal(new URL(requests[0].url).searchParams.get("filter"), "type:journal-article");
    assert.equal(paper.doi, items.includes(same) ? doi : "");
    assert.equal(paper.type, items.includes(same) ? "article" : "misc");
  }
});

test("failed network lookup preserves preprint or parsed journal reference", async () => {
  for (const jref of ["Rev.Mod.Phys.82:3045,2010", ""]) {
    const {send, messages} = setup({jref});
    const result = await send(arxiv);
    assert.match(result.note, /unavailable/);
    assert.equal(messages[0].paper.journal, jref ? "Rev.Mod.Phys." : "");
    assert.equal(messages[0].paper.doi, "");
    assert.equal(messages[0].paper.url, "https://arxiv.org/abs/1002.3895");
  }
});

test("arXiv PDF fallback accepts legacy identifiers and removes version suffixes", async () => {
  const {send, messages, requests} = setup({pdf: true});
  await send("https://arxiv.org/pdf/cond-mat/9912345v2.pdf#page=9");
  assert.equal(requests[0].url, "https://arxiv.org/abs/cond-mat/9912345");
  assert.equal(messages[0].paper.arxiv, "cond-mat/9912345");
});

test("APS article metadata saves directly, no network lookup required", async () => {
  const {send, messages, requests} = setup({tags: {
    citation_title: publication.title[0], citation_author: ["M. Z. Hasan", "C. L. Kane"],
    citation_journal_title: publication["container-title"][0], citation_publication_date: "2010-11-08",
    citation_volume: "82", citation_issue: "4", citation_firstpage: "3045", citation_lastpage: "3067",
  }});
  await send(aps + "?ref=foo#abstract");
  assert.equal(requests.length, 0);
  assert.equal(messages[0].paper.doi, doi);
  assert.equal(messages[0].paper.pages, "3045–3067");
  assert.equal(messages[0].paper.year, "2010");
});

test("an APS PDF URL suffices even when scripts are restricted", async () => {
  const newDoi = "10.1103/abcd-1234";
  const {send, messages} = setup({pdf: true, lookup: {...publication, DOI: newDoi, "article-number": "012345"}});
  await send("https://journals.aps.org/prl/pdf/" + newDoi);
  assert.equal(messages[0].paper.doi, newDoi);
  assert.equal(messages[0].paper.pages, "012345");
  assert.equal(messages[0].paper.authors[1], "Kane, C. L.");
});

test("unsupported pages and untrusted messages never reach the host", async () => {
  const {send, messages, badges} = setup({tags: {}});
  assert.equal(send(arxiv, "https://example.org"), undefined);
  assert.equal((await send("https://example.org")).ok, false);
  assert.equal((await send("about:config")).ok, false);
  assert.equal(messages.length, 0);
  assert.equal(badges.at(-1), "!");
});

test("native errors are visible and duplicate result is kept", async () => {
  const fail = setup({host: () => {throw new Error("host not found");}});
  assert.match((await fail.send(arxiv)).error, /Connect Firefox/);
  const duplicate = setup({host: () => ({ok: true, action: "unchanged", title: "Example"})});
  assert.equal((await duplicate.send(arxiv)).action, "unchanged");
});
