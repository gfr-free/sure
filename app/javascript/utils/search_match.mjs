// One search rule for every picker list (list-filter, category-select).
// A row is searched by its shown label (data-filter-name) plus any extra
// names in data-filter-terms (a JSON array), e.g. a default category's
// stored name next to its translated one.

// Case- and diacritic-insensitive: "prestecs" should match "Prèstecs".
// NFD splits each accented char into base char + combining mark, then
// \p{Mark} strips the marks, so both sides compare on bare base characters.
// Not \p{Diacritic}: that property is broader than combining marks — it
// also covers standalone characters like "^", "`", the middot, and
// modifier letters (e.g. the Hawaiian ʻokina) — so a query of just one of
// those would normalize to "", and "".includes() matches everything,
// silently showing every row instead of filtering.
// Underscores read as spaces, so an identifier typed as "America/New_York"
// finds its label "America/New York".
export function normalizeSearchText(value) {
  return String(value ?? "")
    .normalize("NFD")
    .replace(/\p{Mark}/gu, "")
    .replaceAll("_", " ")
    .toLowerCase();
}

// Parsed once per attribute value: filtering runs on every keystroke.
const parsedTerms = new WeakMap();

function filterTerms(element) {
  const { filterTerms } = element.dataset;
  if (!filterTerms) return [];

  const cached = parsedTerms.get(element);
  if (cached?.source === filterTerms) return cached.terms;

  let terms = [];
  try {
    const parsed = JSON.parse(filterTerms);
    if (Array.isArray(parsed)) {
      terms = parsed.filter((term) => typeof term === "string" && term.length > 0);
    }
  } catch {
    // A malformed attribute leaves the label as the only name.
  }

  parsedTerms.set(element, { source: filterTerms, terms });
  return terms;
}

// Every name a row can be found by, as written (not normalized).
export function searchNames(element) {
  const { filterName } = element.dataset;
  const names = filterName ? [filterName, ...filterTerms(element)] : filterTerms(element);
  return [...new Set(names)];
}

// The name that identifies the row: the first of data-filter-terms (for a
// category its stored name, see CategoriesHelper#category_search_data), else
// the label.
export function primarySearchName(element) {
  return filterTerms(element)[0] ?? element.dataset.filterName ?? "";
}

// Whether the query, once normalized, still has something to search for.
export function hasSearchQuery(rawQuery) {
  return normalizeSearchText(String(rawQuery ?? "").trim()).length > 0;
}

// Only a genuinely empty query means "show everything". A non-empty query
// that normalizes away to "" (e.g. a lone combining mark) must still match
// nothing — "".includes("") is true, so without this split it would show
// every row instead of filtering.
// Surrounding spaces are ignored, so a query of only spaces counts as empty.
// Each word must appear in the same name, in any order: "drink food" finds
// "Food & Drink".
export function matchesSearch(element, rawQuery) {
  const trimmed = String(rawQuery ?? "").trim();
  if (trimmed.length === 0) return true;

  const words = normalizeSearchText(trimmed).split(/\s+/).filter(Boolean);
  if (words.length === 0) return false;

  return searchNames(element).some((name) => {
    const text = normalizeSearchText(name);
    return words.every((word) => text.includes(word));
  });
}

// Whether a typed name is an existing one: exact but for case and Unicode
// form, so "Café" can sit next to "Cafe" yet a pasted decomposed "Café"
// still counts as the existing one. This decides whether "create" is
// offered.
export function exactName(value) {
  // toLowerCase, not toLocaleLowerCase: in a Turkish browser the latter
  // turns "I" into a dotless "ı", so "Income" would not equal "income".
  return String(value ?? "").trim().normalize("NFC").toLowerCase();
}

// Enter and Escape that finish an IME composition must not act on the list.
// Safari reports the committing Enter with keyCode 229 and isComposing false.
export function isComposing(event) {
  return event.isComposing || event.keyCode === 229;
}

// One Enter rule for every picker's search box:
// 1. Enter never submits the surrounding form (callers preventDefault).
// 2. It picks the row the search names (enterMatch): the stored name, else
//    the exact shown name, else the only name equal once Latin accents are
//    ignored ("epicerie fine" → "Épicerie fine").
// 3. With no named row, Enter creates while a "create" row shows.
// 4. Otherwise it picks the first visible row (enterFallback), never the
//    blank "None" row, so a partial search cannot clear the field.
// 5. An empty search picks nothing.
// enterTarget is 2 and 4 for lists without a create row.
export function isConfirmingEnter(event) {
  return event.key === "Enter" && !isComposing(event);
}

// Rows that may be an Enter target: a row marked data-filter-context is
// shown only as context around a hit.
function enterRows(rows) {
  return rows.filter((row) => !row.hasAttribute?.("data-filter-context"));
}

// The existing row the search names. Several rows equal once accents are
// ignored ("Résumé", "Resumé") give no single answer. blank: false leaves
// out the blank "None" row, for a picker whose create row is showing: the
// typed name is then a new one, not a request to clear the field.
export function enterMatch(rows, rawQuery, { blank = true } = {}) {
  if (!hasSearchQuery(rawQuery)) return undefined;

  const hits = enterRows(rows).filter(
    (row) => blank || !row.hasAttribute?.("data-filter-blank"),
  );
  const exact = exactMatch(hits, rawQuery);
  if (exact) return exact;

  const query = String(rawQuery).trim();
  const folded = hits.filter((row) =>
    searchNames(row).some((name) => sameNameIgnoringLatinAccents(name, query)),
  );
  return folded.length === 1 ? folded[0] : undefined;
}

// The first visible row a partial search falls back to.
export function enterFallback(rows) {
  return enterRows(rows).find((row) => !row.hasAttribute?.("data-filter-blank"));
}

// enterMatch, else (firstVisible) enterFallback. firstVisible: false is for
// a list where one Enter acts on many records (categorize assigns a group).
export function enterTarget(rows, rawQuery, { firstVisible = true } = {}) {
  if (!hasSearchQuery(rawQuery)) return undefined;
  return enterMatch(rows, rawQuery) ?? (firstVisible ? enterFallback(rows) : undefined);
}

// Whether two names are the same once accents on Latin letters are
// ignored. Marks on other scripts stay: without them Japanese dakuten, Indic
// vowel signs or the Cyrillic "й" spell a different word. Letters without a
// decomposition ("ł", "ø", "ß") are not folded.
export function sameNameIgnoringLatinAccents(a, b) {
  return foldLatinAccents(a) === foldLatinAccents(b);
}

// The browser twin of Category#display_sort_key (without its id tie-break).
export function displaySortKey(value) {
  return foldLatinAccents(value);
}

function foldLatinAccents(value) {
  return String(value ?? "")
    .normalize("NFD")
    .replace(/(\p{Script=Latin})\p{Mark}+/gu, "$1")
    .normalize("NFC")
    .toLowerCase();
}

// The visible row the query names exactly, preferring a row whose stored
// name it is: two categories can show the same name (a default one
// translated, a custom one stored under that label).
export function exactMatch(rows, rawQuery) {
  const query = exactName(rawQuery);
  if (query.length === 0) return undefined;

  return (
    rows.find((row) => exactName(primarySearchName(row)) === query) ??
    rows.find((row) => namesExactly(row, rawQuery))
  );
}

export function namesExactly(element, rawQuery) {
  const query = exactName(rawQuery);
  if (query.length === 0) return false;

  return searchNames(element).some((name) => exactName(name) === query);
}

// Widens matches to a two-level tree (categories and their subcategories).
// Each row is { id, parentId, direct }, where `direct` says whether the row
// matched by its own names (matchesSearch). A row stays visible when it
// matched itself, when its parent matched (searching "Car" keeps "Fuel"
// under "Car"), or when one of its children matched (searching "Fuel" keeps
// "Car" above it for context). Rows without an id or parentId only ever
// match directly.
//
// With wholeGroups, a matching subcategory shows its whole group (parent and
// siblings). Checkbox lists need that: checking a parent there checks all of
// its subcategories, so none of them may be hidden while the parent shows.
export function expandTreeMatches(rows, { wholeGroups = false } = {}) {
  const matchedIds = new Set();
  const parentsOfMatches = new Set();
  const childCounts = new Map();
  if (wholeGroups) {
    for (const { parentId } of rows) {
      if (parentId) childCounts.set(parentId, (childCounts.get(parentId) ?? 0) + 1);
    }
  }

  for (const row of rows) {
    if (!row.direct) continue;
    if (row.id) matchedIds.add(row.id);
    // A row that can show its full path needs no separate parent for
    // context. Keep the parent and siblings together for cascading controls.
    if (row.parentId && (!row.inlineParent || childCounts.get(row.parentId) > 1)) {
      parentsOfMatches.add(row.parentId);
      if (wholeGroups) matchedIds.add(row.parentId);
    }
  }

  return rows.map(
    (row) =>
      row.direct ||
      Boolean(row.parentId && matchedIds.has(row.parentId)) ||
      Boolean(row.id && parentsOfMatches.has(row.id)),
  );
}

// The tree position of a row rendered with CategoriesHelper#category_search_data.
export function treeRow(element, direct) {
  return {
    id: element.dataset.filterId,
    parentId: element.dataset.filterParentId,
    inlineParent: Boolean(element.dataset.filterParentId && element.querySelector("[data-full-name]")),
    direct,
  };
}

// Rows a search actually found, as opposed to a parent the tree rule shows
// only for context (list-filter and category-select mark those with
// data-filter-context). Keyboard selection and Enter start at a found row.
export function isSearchHit(element) {
  return !element.hasAttribute("data-filter-context");
}

export function firstSearchHit(elements) {
  return Array.from(elements).find(isSearchHit);
}
