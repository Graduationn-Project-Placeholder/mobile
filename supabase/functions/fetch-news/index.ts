// fetch-news wiring. A daily Supabase Cron job calls it with the header
// "Authorization: Bearer <service role key>". The job is set up once in the
// dashboard, so the key never sits in a migration.

import { createClient } from "npm:@supabase/supabase-js@2.45.0";
import { fetchFeed, handleFetchNews, type NewsStore } from "./news.ts";

const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const db = createClient(Deno.env.get("SUPABASE_URL")!, serviceKey, { auth: { persistSession: false } });

const store: NewsStore = {
  async activeFeeds() {
    const { data, error } = await db.from("news_feeds").select("id, url").eq("is_active", true);
    if (error) throw error;
    return data ?? [];
  },
  async saveItems(rows) {
    const { data, error } = await db
      .from("news_items")
      .upsert(rows, { onConflict: "link", ignoreDuplicates: true })
      .select("id");
    if (error) throw error;
    return data?.length ?? 0;
  },
  async markFeed(id, patch) {
    const { error } = await db.from("news_feeds").update(patch).eq("id", id);
    if (error) console.error(`updating feed ${id} failed: ${error.message}`);
  },
};

Deno.serve((req) =>
  handleFetchNews(req, { store, fetchText: (url) => fetchFeed(url), now: Date.now, serviceKey, log: console.error })
);
