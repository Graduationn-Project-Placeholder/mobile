// fetch-news: once a day, read the admin's RSS and Atom feeds and keep the
// items that mention an outage (docs/09 section 7). The feed never sends an
// alert; the admin reads the list and decides.
//
// The parser is a few regular expressions: feeds are small and flat, and the
// fields kept (title, link, summary, date) sit one level under each item.

import { isServiceCall, json } from "../_shared/http.ts";

export const KEYWORDS_AR = ["انقطاع", "فصل التيار", "تخفيف الأحمال", "صيانة", "الكهرباء"];
export const KEYWORDS_EN = ["outage", "power cut", "blackout", "load shedding", "maintenance"];
export const MAX_FEED_BYTES = 2_000_000;
export const FETCH_TIMEOUT_MS = 15_000;
const SUMMARY_MAX = 500;

export interface FeedItem {
  title: string;
  link: string;
  summary: string | null;
  published_at: string | null;
}

export interface NewsRow extends FeedItem {
  feed_id: string;
  matched_keywords: string[];
  language: "ar" | "en";
}

const ENTITIES: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'" };

function entities(s: string): string {
  return s.replace(/&(#x[0-9a-f]+|#\d+|amp|lt|gt|quot|apos);/gi, (_, e: string) => {
    if (e[0] === "#") {
      const n = e[1] === "x" || e[1] === "X" ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10);
      return n > 0 && n <= 0x10ffff ? String.fromCodePoint(n) : "";
    }
    return ENTITIES[e.toLowerCase()];
  });
}

/** CDATA sections are kept as written; entities are decoded everywhere else. */
export function decode(s: string): string {
  return s
    .split(/(<!\[CDATA\[[\s\S]*?\]\]>)/)
    .map((part) => (part.startsWith("<![CDATA[") ? part.slice(9, -3) : entities(part)))
    .join("");
}

/** Text without HTML tags and with single spaces. */
const plain = (s: string): string => s.replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim();

function field(block: string, tags: string[]): string | null {
  for (const t of tags) {
    const m = block.match(new RegExp(`<${t}(?:\\s[^>]*)?>([\\s\\S]*?)</${t}>`, "i"));
    if (m) {
      const text = plain(decode(m[1]));
      if (text) return text;
    }
  }
  return null;
}

/** Atom: the first <link href> with no rel or rel="alternate". */
function atomLink(block: string): string | null {
  for (const m of block.matchAll(/<link\b([^>]*)>/gi)) {
    const href = m[1].match(/\bhref\s*=\s*["']([^"']+)["']/i);
    const rel = m[1].match(/\brel\s*=\s*["']([^"']+)["']/i);
    if (href && (!rel || rel[1] === "alternate")) return entities(href[1]).trim();
  }
  return null;
}

export function parseFeed(xml: string): FeedItem[] {
  const root = xml.match(/<(rss|feed|rdf:RDF)[\s>]/i);
  if (!root) throw new Error("not an RSS or Atom feed");
  if (!new RegExp(`</${root[1]}\\s*>`, "i").test(xml)) throw new Error("the feed is cut off");

  const items: FeedItem[] = [];
  for (const m of xml.matchAll(/<(item|entry)(?:\s[^>]*)?>([\s\S]*?)<\/\1>/gi)) {
    const block = m[2];
    const title = field(block, ["title"]);
    const link = field(block, ["link"]) ?? atomLink(block);
    if (!title || !link || !/^https?:\/\//i.test(link)) continue;
    const summary = field(block, ["description", "summary", "content"]);
    const date = field(block, ["pubDate", "published", "updated", "dc:date"]);
    const t = date ? Date.parse(date) : NaN;
    items.push({
      title,
      link,
      summary: summary ? summary.slice(0, SUMMARY_MAX) : null,
      published_at: Number.isFinite(t) ? new Date(t).toISOString() : null,
    });
  }
  return items;
}

/** Arabic spelled several ways: no diacritics or tatweel, one alef, one yeh. */
export function normalizeArabic(s: string): string {
  return s.replace(/[\u064B-\u0652\u0640]/g, "").replace(/[أإآ]/g, "ا").replace(/ى/g, "ي");
}

export function matchKeywords(text: string): string[] {
  const ar = normalizeArabic(text);
  const en = text.toLowerCase();
  return [
    ...KEYWORDS_AR.filter((k) => ar.includes(normalizeArabic(k))),
    ...KEYWORDS_EN.filter((k) => en.includes(k)),
  ];
}

/** Arabic when Arabic letters outnumber Latin ones. */
export function detectLanguage(text: string): "ar" | "en" {
  const ar = (text.match(/[\u0600-\u06FF]/g) ?? []).length;
  const latin = (text.match(/[a-z]/gi) ?? []).length;
  return ar > latin ? "ar" : "en";
}

/** The matching items of one feed, once per link. */
export function keepItems(feedId: string, items: FeedItem[]): NewsRow[] {
  const byLink = new Map<string, NewsRow>();
  for (const it of items) {
    const text = `${it.title} ${it.summary ?? ""}`;
    const matched = matchKeywords(text);
    if (matched.length === 0 || byLink.has(it.link)) continue;
    byLink.set(it.link, { ...it, feed_id: feedId, matched_keywords: matched, language: detectLanguage(text) });
  }
  return [...byLink.values()];
}

export async function fetchFeed(url: string, fetchFn: typeof fetch = fetch): Promise<string> {
  const res = await fetchFn(url, {
    signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
    headers: { "User-Agent": "EcoWatt-news/1.0", Accept: "application/rss+xml, application/atom+xml, text/xml" },
  });
  if (!res.ok) {
    await res.body?.cancel();
    throw new Error(`HTTP ${res.status}`);
  }
  const text = await res.text();
  if (text.length > MAX_FEED_BYTES) throw new Error("the feed is larger than 2 MB");
  return text;
}

export interface Feed {
  id: string;
  url: string;
}

export interface NewsStore {
  activeFeeds(): Promise<Feed[]>;
  /** Insert, skipping links already stored; returns how many were new. */
  saveItems(rows: NewsRow[]): Promise<number>;
  markFeed(id: string, patch: { last_fetched_at?: string; last_error: string | null }): Promise<void>;
}

export interface NewsDeps {
  store: NewsStore;
  fetchText: (url: string) => Promise<string>;
  now: () => number;
  serviceKey: string;
  log: (message: string) => void;
}

export async function handleFetchNews(req: Request, deps: NewsDeps): Promise<Response> {
  const { store, log } = deps;
  if (req.method !== "POST") return json(405, { error: "method not allowed" });
  if (!isServiceCall(req, deps.serviceKey)) return json(401, { error: "service key required" });

  const feeds = await store.activeFeeds();
  let kept = 0;
  let failed = 0;
  for (const feed of feeds) {
    // One feed down or broken never stops the others.
    try {
      const rows = keepItems(feed.id, parseFeed(await deps.fetchText(feed.url)));
      if (rows.length > 0) kept += await store.saveItems(rows);
      await store.markFeed(feed.id, { last_fetched_at: new Date(deps.now()).toISOString(), last_error: null });
    } catch (e) {
      failed++;
      const message = (e as Error).message.slice(0, 300);
      log(`fetch-news ${feed.url}: ${message}`);
      await store.markFeed(feed.id, { last_error: message });
    }
  }
  return json(200, { feeds: feeds.length, failed, kept });
}
