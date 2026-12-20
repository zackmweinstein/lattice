// Runs in the active tab, or on the public abstract fetched for an arXiv PDF.
// Keep this function self-contained. Firefox serializes it for executeScript.
function readArticle(doc = document) {
  const clean = value => (value || "").replace(/\s+/g, " ").trim();
  const text = selector => clean(doc.querySelector(selector)?.textContent);
  const tags = new Map();
  for (const el of doc.querySelectorAll("head meta[content]")) {
    const name = (el.name || el.getAttribute("property") || "").toLowerCase();
    const value = clean(el.content);
    if (!name || !value) continue;
    if (!tags.has(name)) tags.set(name, []);
    tags.get(name).push(value);
  }
  const values = (...names) => tags.get(names.find(name => tags.has(name))) || [];
  const meta = (...names) => values(...names)[0] || "";
  const date = meta("citation_publication_date", "citation_date", "citation_online_date",
                    "dc.date", "dc.date.issued", "article:published_time");
  const [, year, month] = date.match(/\b((?:18|19|20)\d{2})(?:[-/](\d{1,2}))?/) || [];
  const first = meta("citation_firstpage", "citation_article_number", "citation_elocation_id");
  const last = meta("citation_lastpage");
  const authors = values("citation_author", "dc.creator", "dcterms.creator");
  const preprint = meta("citation_arxiv_id") || text(".arxivid a");
  const related = doc.querySelector("td.doi a, #doi-link, .metatable a[href*='doi.org/10.1103/']");
  const dois = [related?.getAttribute("href"), ...values("citation_doi", "dc.identifier.doi",
    "dc.doi", "doi", "dc.identifier", "dcterms.identifier")];
  const doi = dois.map(s => s?.match(/10\.\d{4,9}\/[^\s<>"?#]+/i)?.[0])
    .find(id => id && !/^10\.48550\/arxiv\./i.test(id));
  const body = [...doc.querySelectorAll("section.abstract p, #abstract p, .article-abstract p")]
    .map(p => clean(p.textContent)).join(" ");
  return {
    title: meta("citation_title", "dc.title", "dcterms.title")
      || (preprint ? text("h1.title").replace(/^Title:\s*/i, "") : ""),
    authors: authors.length ? authors : [...doc.querySelectorAll(".authors a")]
      .map(el => clean(el.textContent)).filter(Boolean),
    abstract: meta("citation_abstract", "dc.description", "dcterms.abstract")
      || text("blockquote.abstract").replace(/^Abstract:\s*/i, "")
      || body || meta("og:description", "description"),
    journal: meta("citation_journal_title", "citation_journal_abbrev", "prism.publicationname"),
    publisher: meta("citation_publisher", "dc.publisher"),
    year: year || "", month: month ? String(Number(month)) : "",
    volume: meta("citation_volume", "prism.volume"),
    number: meta("citation_issue", "prism.number"),
    pages: first && last && first !== last ? first + "–" + last : first || meta("citation_pages"),
    doi: doi || "", arxiv: preprint,
    journalRef: text("td.jref"),
  };
}

function arxivID(value) {
  const id = /^(?:arxiv:\s*)?(\d{4}\.\d{4,5}|[a-z.-]+\/\d{7})(?:v\d+)?(?:\.pdf)?\/?$/i;
  return value?.trim().match(id)?.[1] || "";
}

// Common arXiv journal reference formats provide a useful offline fallback.
function journalDetails(ref) {
  const match = ref?.match(/^([A-Za-z][A-Za-z.\s&-]*?)\s*(\d+)[,: ]+\s*([A-Za-z]?\d+[A-Za-z]?)[,\s(]+(\d{4})\)?\.?$/);
  if (!match) return {};
  const [,journal, volume, pages, year] = match;
  return {journal, volume, pages, year, month: ""};
}

function plainText(value) {
  return String(value || "").replace(/<\/?[\w:-]+(?:\s[^>]*)?>/g, "")
    .replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
    .replace(/\s+/g, " ").replace(/\s+([:,])/g, "$1").trim();
}

function matchesPublication(paper, item) {
  if (item.type !== "journal-article" || !item.DOI || !item["container-title"]?.[0]) return false;
  if (paper.doi) return item.DOI.toLowerCase() === paper.doi.toLowerCase();
  // Crossref ranks partial matches highly. Require a full normalized title and
  // first author match before adding a DOI the authors didn't supply.
  const normalize = s => plainText(s).toLowerCase().normalize("NFKD").replace(/[^\p{L}\p{N}+=−]/gu, "");
  const first = paper.authors[0] || "";
  const surname = first.includes(",") ? first.split(",")[0] : first.split(" ").pop();
  const family = normalize(item.author?.[0]?.family);
  const title = normalize(paper.title);
  return title.length >= 10 && title === normalize(item.title?.[0]) &&
    family && family === normalize(surname);
}

async function crossref(paper) {
  let url = "https://api.crossref.org/works";
  if (paper.doi) {
    url += "/" + paper.doi.split("/").map(encodeURIComponent).join("/");
  } else {
    url += "?" + new URLSearchParams({
      "query.bibliographic": (paper.title + " " + paper.authors[0]).slice(0, 350),
      filter: "type:journal-article", rows: 3,
    });
  }
  const response = await fetch(url, {
    credentials: "omit", referrerPolicy: "no-referrer", signal: AbortSignal.timeout(1600),
  });
  if (!response.ok) throw new Error("Crossref unavailable");
  const {message} = await response.json();
  const item = (paper.doi ? [message] : message.items).find(record => matchesPublication(paper, record));
  if (!item) return null;
  const date = (item["published-print"] || item.published || item.issued)?.["date-parts"]?.[0];
  return {
    // Don't flatten a MathML formula when arXiv provides usable TeX.
    title: paper.title && /<(?:mml:)?math\b/i.test(item.title?.[0]) ? "" : plainText(item.title?.[0]),
    authors: (item.author || []).map(a => a.name || [a.family, a.given].filter(Boolean).join(", ")).filter(Boolean),
    journal: plainText(item["container-title"][0]), publisher: plainText(item.publisher),
    year: String(date?.[0] || ""), month: String(date?.[1] || ""),
    volume: String(item.volume || ""), number: String(item.issue || ""),
    pages: String(item["article-number"] || item.page || ""),
    doi: paper.doi || item.DOI, abstract: plainText(item.abstract),
  };
}

async function capture(tabId, address) {
  if (!/^https?:\/\//i.test(address)) throw new Error("Open the paper on arXiv or its journal website.");
  const url = new URL(address);
  const onArxiv = /(^|\.)arxiv\.org$/.test(url.hostname);
  const onAPS = /(^|\.)aps\.org$/.test(url.hostname);
  const id = onArxiv && arxivID(url.pathname.replace(/^\/(?:abs|html|pdf)\//, ""));
  const apsDOI = onAPS && url.pathname.match(/10\.1103\/[\w.-]+/i)?.[0];
  let page = {};
  try {
    const [frame] = await browser.scripting.executeScript({target: {tabId}, func: readArticle});
    page = frame?.result || {};
  } catch {
    // Firefox restricts scripts in PDF tabs. Their URLs still identify the paper.
  }
  if (id && (!page.title || !page.authors?.length || !url.pathname.startsWith("/abs/"))) {
    try {
      const response = await fetch("https://arxiv.org/abs/" + id, {
        credentials: "omit", referrerPolicy: "no-referrer", signal: AbortSignal.timeout(2800),
      });
      if (!response.ok) throw new Error();
      page = readArticle(new DOMParser().parseFromString(await response.text(), "text/html"));
    } catch {
      throw new Error("Couldn’t read the arXiv abstract. Open the abstract page and try again.");
    }
  }
  const {journalRef, ...paper} = page;
  paper.arxiv = id || arxivID(page.arxiv);
  paper.doi = apsDOI || page.doi || "";
  paper.authors ||= [];
  if (onArxiv && !id) throw new Error("Open a single arXiv paper to save it.");
  if (!paper.doi && (!paper.title || !paper.authors.length || !(paper.arxiv || paper.journal))) {
    throw new Error("No paper metadata found. Try the journal’s article page or an arXiv abstract.");
  }
  if (onArxiv) Object.assign(paper, journalDetails(journalRef));
  let note = "";
  if (onArxiv || (paper.doi && !(paper.title && paper.authors.length && paper.journal && paper.year && paper.pages))) {
    try {
      const published = await crossref(paper);
      if (published) {
        for (const [key, value] of Object.entries(published)) {
          if (!value?.length) continue;
          if (!paper[key]?.length || (onArxiv && key !== "abstract" && key !== "authors")) paper[key] = value;
        }
        if (onArxiv && !published.month) paper.month = "";
        if (onArxiv) note = "Journal version found · " + paper.journal;
      } else if (onArxiv) {
        // arXiv's "Related DOI" can refer to a non-journal object.
        paper.doi = "";
        note = "No confident journal match on Crossref";
      }
    } catch {
      note = "Crossref unavailable · Used page details";
    }
  }
  if (!paper.title || !paper.authors.length) {
    throw new Error("Couldn’t find the title and authors. Try the article’s abstract page.");
  }
  paper.url = paper.doi ? "https://doi.org/" + paper.doi :
    paper.arxiv ? "https://arxiv.org/abs/" + paper.arxiv : url.origin + url.pathname;
  paper.type = onArxiv && !paper.journal && !paper.doi ? "misc" : "article";
  return {paper, note};
}
