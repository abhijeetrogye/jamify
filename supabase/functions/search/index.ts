// Search and pasted-link lookup (logic.md 11). The YouTube key never leaves the server.
// Request: POST { query } or POST { videoId }, with the user's JWT.
import { createClient } from 'npm:@supabase/supabase-js@2';

const SEARCH_DAILY_CAP = 20;          // uncached searches per user per UTC day
const SEARCH_CACHE_TTL_DAYS = 30;
const SEARCH_RESULTS = 10;
const SONG_MIN_S = 30;
const SONG_MAX_S = 240 * 60;          // SONG_MAX_MIN

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });

const admin = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { persistSession: false } },
);

const YT_KEY = Deno.env.get('YOUTUBE_API_KEY') ?? '';

/** Trim, lowercase, collapse spaces, strip leading and trailing punctuation. */
export function normalizeQuery(raw: string): string {
  return raw
    .trim()
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/gu, '');
}

/** ISO 8601 duration (PT1H2M3S) to seconds. */
export function isoDurationToSeconds(iso: string): number {
  const m = /^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?)?$/.exec(iso);
  if (!m) return 0;
  const [, d, h, min, s] = m;
  return (
    Number(d ?? 0) * 86400 +
    Number(h ?? 0) * 3600 +
    Number(min ?? 0) * 60 +
    Number(s ?? 0)
  );
}

type Song = {
  video_id: string;
  title: string;
  channel: string;
  thumbnail: string | null;
  duration_ms: number;
};

/** Keeps only songs that can play in the room: embeddable, not live, reasonable length. */
export function keepPlayable(items: any[]): Song[] {
  const out: Song[] = [];
  for (const item of items) {
    const seconds = isoDurationToSeconds(item.contentDetails?.duration ?? '');
    const live = item.snippet?.liveBroadcastContent && item.snippet.liveBroadcastContent !== 'none';
    if (!item.status?.embeddable) continue;
    if (live) continue;
    if (seconds < SONG_MIN_S || seconds > SONG_MAX_S) continue;
    out.push({
      video_id: item.id,
      title: item.snippet?.title ?? '',
      channel: item.snippet?.channelTitle ?? '',
      thumbnail:
        item.snippet?.thumbnails?.medium?.url ?? item.snippet?.thumbnails?.default?.url ?? null,
      duration_ms: seconds * 1000,
    });
  }
  return out;
}

class QuotaError extends Error {}

async function ytFetch(url: string): Promise<any> {
  const res = await fetch(`${url}&key=${YT_KEY}`);
  if (res.status === 403) {
    const body = await res.json().catch(() => ({}));
    const reason = body?.error?.errors?.[0]?.reason ?? '';
    if (reason === 'quotaExceeded' || reason === 'dailyLimitExceeded') {
      throw new QuotaError('quota');
    }
  }
  if (!res.ok) throw new Error(`youtube ${res.status}`);
  return res.json();
}

/** Next midnight Pacific (YouTube quota reset), approximated as 08:00 UTC. */
function nextQuotaReset(now = new Date()): Date {
  const d = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate(), 8));
  if (d <= now) d.setUTCDate(d.getUTCDate() + 1);
  return d;
}

async function quotaExhausted(): Promise<boolean> {
  const { data } = await admin
    .from('api_quota')
    .select('exhausted_until')
    .eq('name', 'youtube')
    .maybeSingle();
  return !!data && new Date(data.exhausted_until) > new Date();
}

async function markQuotaExhausted() {
  await admin.from('api_quota').upsert({
    name: 'youtube',
    exhausted_until: nextQuotaReset().toISOString(),
  });
}

async function fetchDetails(ids: string[]): Promise<any[]> {
  if (ids.length === 0) return [];
  const url =
    'https://www.googleapis.com/youtube/v3/videos?part=snippet,contentDetails,status' +
    `&id=${ids.join(',')}`;
  const data = await ytFetch(url); // about 1 quota unit
  return data.items ?? [];
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  const token = req.headers.get('Authorization')?.replace('Bearer ', '') ?? '';
  const { data: userData, error: userError } = await admin.auth.getUser(token);
  if (userError || !userData.user) return json({ error: 'unauthorized' }, 401);
  const userId = userData.user.id;

  let body: { query?: string; videoId?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: 'bad_request' }, 400);
  }

  try {
    // Pasted link: one videos.list call, never capped (logic.md 11.3).
    if (body.videoId !== undefined) {
      if (!/^[A-Za-z0-9_-]{11}$/.test(body.videoId)) return json({ error: 'invalid_video' }, 400);
      if (await quotaExhausted()) return json({ error: 'quota_exhausted' }, 503);
      const items = keepPlayable(await fetchDetails([body.videoId]));
      if (items.length === 0) return json({ error: 'not_playable' }, 422);
      return json({ results: items, cached: false });
    }

    const key = normalizeQuery(body.query ?? '');
    if (key.length < 2) return json({ error: 'query_too_short' }, 400);

    // 1. Cache hit: free, no cap.
    const cutoff = new Date(Date.now() - SEARCH_CACHE_TTL_DAYS * 86400_000).toISOString();
    const { data: cached } = await admin
      .from('search_cache')
      .select('results')
      .eq('query_key', key)
      .gt('fetched_at', cutoff)
      .maybeSingle();
    if (cached) return json({ results: cached.results, cached: true });

    // 2. Per-user daily cap (cache misses only).
    const day = new Date().toISOString().slice(0, 10);
    const { data: usage } = await admin
      .from('search_usage')
      .select('count')
      .eq('user_id', userId)
      .eq('day', day)
      .maybeSingle();
    if ((usage?.count ?? 0) >= SEARCH_DAILY_CAP) return json({ error: 'daily_cap' }, 429);

    // 3. Quota flag.
    if (await quotaExhausted()) return json({ error: 'quota_exhausted' }, 503);

    // 4. YouTube: search (100 units) then details (about 1 unit).
    let searchData: any;
    try {
      searchData = await ytFetch(
        'https://www.googleapis.com/youtube/v3/search?part=snippet&type=video' +
          `&maxResults=${SEARCH_RESULTS}&q=${encodeURIComponent(key)}`,
      );
    } catch (e) {
      if (e instanceof QuotaError) {
        await markQuotaExhausted();
        return json({ error: 'quota_exhausted' }, 503);
      }
      throw e;
    }
    const ids = (searchData.items ?? []).map((i: any) => i.id?.videoId).filter(Boolean) as string[];
    const results = keepPlayable(await fetchDetails(ids));

    // 5. Store and count.
    await admin.from('search_cache').upsert({
      query_key: key,
      results,
      fetched_at: new Date().toISOString(),
    });
    await admin.from('search_usage').upsert({
      user_id: userId,
      day,
      count: (usage?.count ?? 0) + 1,
    });

    return json({ results, cached: false });
  } catch (e) {
    if (e instanceof QuotaError) {
      await markQuotaExhausted();
      return json({ error: 'quota_exhausted' }, 503);
    }
    console.error('search failed', e);
    return json({ error: 'search_failed' }, 502);
  }
});
