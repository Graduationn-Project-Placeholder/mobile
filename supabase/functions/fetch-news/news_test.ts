// FN-03 and FN-04 (docs/10-testing.md) plus the parser on RSS, Atom, CDATA and entities.

import { assertEquals, assertMatch, assertRejects, assertThrows } from "jsr:@std/assert@^1.0.0";
import {
  decode,
  detectLanguage,
  type Feed,
  fetchFeed,
  handleFetchNews,
  keepItems,
  matchKeywords,
  MAX_FEED_BYTES,
  type NewsRow,
  type NewsStore,
  normalizeArabic,
  parseFeed,
} from "./news.ts";

const NOW = Date.parse("2027-03-01T05:00:00Z");
const SERVICE = "service-role-key";

const rss = (items: string) =>
  `<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel><title>Feed</title><link>https://example.eg</link>${items}</channel></rss>`;
const item = (title: string, link: string, description = "", pubDate = "Mon, 01 Mar 2027 04:00:00 GMT") =>
  `<item><title>${title}</title><link>${link}</link><description>${description}</description><pubDate>${pubDate}</pubDate></item>`;

const MIXED = rss(
  item("انقطاع التيار الكهربائي عن مناطق في الجيزة غدا", "https://news.eg/ar/1", "لأعمال الصيانة") +
    item("افتتاح معرض الكتاب", "https://news.eg/ar/2", "فعاليات ثقافية") +
    item("Planned power cut in Nasr City on Friday", "https://news.eg/en/1", "For network work") +
    item("Football results", "https://news.eg/en/2", "The league table"),
);

// FN-03 ---------------------------------------------------------------------

Deno.test("FN-03 Arabic and English items: only matching ones kept, with their words and language", () => {
  const rows = keepItems("feed-1", parseFeed(MIXED));
  assertEquals(rows.map((r) => r.link), ["https://news.eg/ar/1", "https://news.eg/en/1"]);
  assertEquals(rows[0].language, "ar");
  assertEquals(rows[0].matched_keywords, ["انقطاع", "صيانة"]);
  assertEquals(rows[1].language, "en");
  assertEquals(rows[1].matched_keywords, ["power cut"]);
  assertEquals(rows[1].feed_id, "feed-1");
  assertEquals(rows[1].published_at, "2027-03-01T04:00:00.000Z");
});

Deno.test("FN-03 every keyword matches, in either the title or the summary", () => {
  const words = [
    "انقطاع",
    "فصل التيار",
    "تخفيف الأحمال",
    "صيانة",
    "الكهرباء",
    "outage",
    "power cut",
    "blackout",
    "load shedding",
    "maintenance",
  ];
  for (const w of words) {
    assertEquals(matchKeywords(`news ${w} today`), [w], `title: ${w}`);
    const [row] = keepItems("f", [{ title: "x", link: "https://a.eg/1", summary: `about ${w}`, published_at: null }]);
    assertEquals(row?.matched_keywords, [w], `summary: ${w}`);
  }
});

Deno.test("FN-03 English matching ignores case and catches plurals", () => {
  assertEquals(matchKeywords("BLACKOUT expected; Outages reported; Scheduled Maintenance"), [
    "outage",
    "blackout",
    "maintenance",
  ]);
});

Deno.test("FN-03 Arabic matching ignores diacritics, tatweel and alef forms", () => {
  assertEquals(matchKeywords("خطة تخفيف الاحمال"), ["تخفيف الأحمال"]); // no hamza
  assertEquals(matchKeywords("انقِطاع"), ["انقطاع"]); // a kasra
  assertEquals(matchKeywords("صيـانة"), ["صيانة"]); // tatweel
  assertEquals(normalizeArabic("إأآى"), "اااي");
});

Deno.test("FN-03 language: Arabic when Arabic letters outnumber Latin ones", () => {
  assertEquals(detectLanguage("انقطاع الكهرباء في EEHC"), "ar");
  assertEquals(detectLanguage("EEHC announces a power cut في"), "en");
  assertEquals(detectLanguage("2027"), "en");
});

Deno.test("FN-03 a link is kept once even when a feed lists it twice", () => {
  const xml = rss(item("Outage A", "https://a.eg/1") + item("Outage A again", "https://a.eg/1"));
  const rows = keepItems("f", parseFeed(xml));
  assertEquals(rows.length, 1);
  assertEquals(rows[0].title, "Outage A");
});

// FN-04 ---------------------------------------------------------------------

class FakeNews implements NewsStore {
  feeds: Feed[] = [];
  links = new Set<string>();
  marks: Array<{ id: string; patch: { last_fetched_at?: string; last_error: string | null } }> = [];
  activeFeeds() {
    return Promise.resolve(this.feeds);
  }
  saveItems(rows: NewsRow[]) {
    let added = 0;
    for (const r of rows) {
      if (!this.links.has(r.link)) {
        this.links.add(r.link);
        added++;
      }
    }
    return Promise.resolve(added);
  }
  markFeed(id: string, patch: { last_fetched_at?: string; last_error: string | null }) {
    this.marks.push({ id, patch });
    return Promise.resolve();
  }
}

function run(store: FakeNews, pages: Record<string, string | Error>, opts: { key?: string; method?: string } = {}) {
  const logs: string[] = [];
  const fetchText = (url: string) => {
    const p = pages[url];
    return p instanceof Error ? Promise.reject(p) : Promise.resolve(p);
  };
  const req = new Request("http://localhost/fetch-news", {
    method: opts.method ?? "POST",
    headers: { Authorization: `Bearer ${opts.key ?? SERVICE}` },
  });
  return handleFetchNews(req, { store, fetchText, now: () => NOW, serviceKey: SERVICE, log: (m) => logs.push(m) })
    .then(async (res) => ({ status: res.status, body: await res.json(), logs }));
}

Deno.test("FN-04 one feed down and one broken: the others are still read", async () => {
  const store = new FakeNews();
  store.feeds = [
    { id: "down", url: "https://down.eg/rss" },
    { id: "broken", url: "https://broken.eg/rss" },
    { id: "good", url: "https://good.eg/rss" },
  ];
  const r = await run(store, {
    "https://down.eg/rss": new Error("HTTP 503"),
    "https://broken.eg/rss": "<html><body>Not a feed</body></html>",
    "https://good.eg/rss": MIXED,
  });
  assertEquals(r.status, 200);
  assertEquals(r.body, { feeds: 3, failed: 2, kept: 2 });
  assertEquals(store.marks, [
    { id: "down", patch: { last_error: "HTTP 503" } },
    { id: "broken", patch: { last_error: "not an RSS or Atom feed" } },
    { id: "good", patch: { last_fetched_at: new Date(NOW).toISOString(), last_error: null } },
  ]);
  assertEquals(r.logs.length, 2);
  assertMatch(r.logs[0], /down\.eg.*HTTP 503/);
});

Deno.test("FN-04 a feed cut off half way is an error, not an empty read", async () => {
  const store = new FakeNews();
  store.feeds = [{ id: "cut", url: "https://cut.eg/rss" }];
  const r = await run(store, { "https://cut.eg/rss": MIXED.slice(0, MIXED.length / 2) });
  assertEquals(r.body, { feeds: 1, failed: 1, kept: 0 });
  assertEquals(store.marks[0].patch, { last_error: "the feed is cut off" });
});

Deno.test("the next day's run stores only new links", async () => {
  const store = new FakeNews();
  store.feeds = [{ id: "good", url: "https://good.eg/rss" }];
  assertEquals((await run(store, { "https://good.eg/rss": MIXED })).body.kept, 2);
  assertEquals((await run(store, { "https://good.eg/rss": MIXED })).body.kept, 0);
});

Deno.test("a feed with no matching items is still marked as read", async () => {
  const store = new FakeNews();
  store.feeds = [{ id: "quiet", url: "https://quiet.eg/rss" }];
  const r = await run(store, { "https://quiet.eg/rss": rss(item("Football results", "https://q.eg/1")) });
  assertEquals(r.body, { feeds: 1, failed: 0, kept: 0 });
  assertEquals(store.marks[0].patch.last_error, null);
});

Deno.test("no active feeds: nothing to do", async () => {
  assertEquals((await run(new FakeNews(), {})).body, { feeds: 0, failed: 0, kept: 0 });
});

Deno.test("only the service key may call it, and only with POST", async () => {
  for (const key of ["", "anon-key", `${SERVICE}!`]) assertEquals((await run(new FakeNews(), {}, { key })).status, 401);
  assertEquals((await run(new FakeNews(), {}, { method: "GET" })).status, 405);
});

// The parser ---------------------------------------------------------------

Deno.test("parseFeed: Atom entries with an alternate link, summary and date", () => {
  const atom = `<?xml version="1.0"?><feed xmlns="http://www.w3.org/2005/Atom"><title>A</title>
    <entry><title type="text">Load shedding schedule</title>
      <link rel="self" href="https://a.eg/self/1"/><link rel="alternate" href="https://a.eg/1"/>
      <summary type="html">&lt;p&gt;Two hours a day&lt;/p&gt;</summary><updated>2027-02-28T22:00:00+02:00</updated></entry>
    <entry><title>No rel</title><link href='https://a.eg/2'/><content type="html">Body</content></entry>
  </feed>`;
  assertEquals(parseFeed(atom), [
    {
      title: "Load shedding schedule",
      link: "https://a.eg/1",
      summary: "Two hours a day",
      published_at: "2027-02-28T20:00:00.000Z",
    },
    { title: "No rel", link: "https://a.eg/2", summary: "Body", published_at: null },
  ]);
});

Deno.test("parseFeed: RDF (RSS 1.0) items with dc:date", () => {
  const rdf = `<rdf:RDF xmlns:rdf="x" xmlns:dc="y"><item rdf:about="https://r.eg/1"><title>Outage</title>
    <link>https://r.eg/1</link><dc:date>2027-03-01T03:00:00Z</dc:date></item></rdf:RDF>`;
  assertEquals(parseFeed(rdf), [{
    title: "Outage",
    link: "https://r.eg/1",
    summary: null,
    published_at: "2027-03-01T03:00:00.000Z",
  }]);
});

Deno.test("parseFeed: CDATA kept as written, HTML stripped, entities decoded", () => {
  const xml = rss(
    `<item><title><![CDATA[Power cut & <b>outage</b> &amp; more]]></title><link>https://c.eg/1?a=1&amp;b=2</link>` +
      `<description>&lt;p&gt;Area &#1575;&#x644;&quot;x&quot; &apos;y&apos; &#0; &#99999999;&lt;/p&gt;</description></item>`,
  );
  const [it] = parseFeed(xml);
  assertEquals(it.title, "Power cut & outage &amp; more");
  assertEquals(it.link, "https://c.eg/1?a=1&b=2");
  assertEquals(it.summary, `Area ال"x" 'y'`);
});

Deno.test("parseFeed: items without a title or an http link are skipped", () => {
  const xml = rss(
    item("", "https://s.eg/1") + item("No link", "") + item("Mail link", "mailto:a@b.eg") +
      item("Script link", "javascript:alert(1)") + item("Good outage", "http://s.eg/2"),
  );
  assertEquals(parseFeed(xml).map((i) => i.title), ["Good outage"]);
});

Deno.test("parseFeed: a bad date is null; a long summary is cut to 500 characters", () => {
  const [it] = parseFeed(rss(item("Outage", "https://d.eg/1", "w ".repeat(600), "someday")));
  assertEquals(it.published_at, null);
  assertEquals(it.summary!.length, 500);
});

Deno.test("parseFeed: not a feed, or cut off", () => {
  assertThrows(() => parseFeed(""), Error, "not an RSS or Atom feed");
  assertThrows(() => parseFeed("<html></html>"), Error, "not an RSS or Atom feed");
  assertThrows(() => parseFeed("<rss><channel><item>"), Error, "cut off");
  assertEquals(parseFeed(rss("")), []);
});

Deno.test("decode: entities outside CDATA only", () => {
  assertEquals(decode("a &amp; b <![CDATA[&amp;]]> &LT;"), "a & b &amp; <");
  assertEquals(decode("&unknown; &#x;"), "&unknown; &#x;");
});

Deno.test("fetchFeed: HTTP errors and oversized feeds are refused", async () => {
  const reply = (body: string, status = 200) => (() => Promise.resolve(new Response(body, { status }))) as typeof fetch;
  assertEquals(await fetchFeed("https://f.eg", reply("<rss></rss>")), "<rss></rss>");
  await assertRejects(() => fetchFeed("https://f.eg", reply("gone", 404)), Error, "HTTP 404");
  await assertRejects(() => fetchFeed("https://f.eg", reply("x".repeat(MAX_FEED_BYTES + 1))), Error, "2 MB");
});

Deno.test("fetchFeed: sends a timeout signal and a user agent", async () => {
  let seen: RequestInit | undefined;
  const fn = ((_u: string, init?: RequestInit) => {
    seen = init;
    return Promise.resolve(new Response("<rss></rss>"));
  }) as typeof fetch;
  await fetchFeed("https://f.eg", fn);
  assertEquals(seen?.signal instanceof AbortSignal, true);
  assertEquals((seen?.headers as Record<string, string>)["User-Agent"], "EcoWatt-news/1.0");
});
