// Signs a short-lived Agora token for someone who has already joined a call.
// The app certificate never leaves this function. The phone sends its user JWT
// and the call id; call_credentials checks membership before anything is signed.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { RtcRole, RtcTokenBuilder } from 'npm:agora-token@2.0.5';

const TOKEN_TTL_S = 60 * 60;

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });

function asCredsMap(data: unknown): Record<string, unknown> | null {
  if (data == null) return null;
  if (typeof data === 'string') {
    try {
      return asCredsMap(JSON.parse(data));
    } catch {
      return null;
    }
  }
  if (Array.isArray(data)) {
    return data.length > 0 ? asCredsMap(data[0]) : null;
  }
  if (typeof data === 'object') return data as Record<string, unknown>;
  return null;
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  const appId = (Deno.env.get('AGORA_APP_ID') ?? '').trim();
  const certificate = (Deno.env.get('AGORA_APP_CERTIFICATE') ?? '').trim();
  if (!appId || !certificate) return json({ error: 'agora_not_configured' }, 503);

  const authHeader = req.headers.get('Authorization') ?? '';
  if (!authHeader.toLowerCase().startsWith('bearer ')) {
    return json({ error: 'not_authenticated' }, 401);
  }

  const url = Deno.env.get('SUPABASE_URL') ?? '';
  const anon = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  if (!url || !anon) return json({ error: 'server_misconfigured' }, 503);

  const userClient = createClient(url, anon, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false },
  });

  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData.user) return json({ error: 'not_authenticated' }, 401);

  const body = await req.json().catch(() => ({}));
  const callId = String((body as { call_id?: unknown }).call_id ?? '');
  if (!callId) return json({ error: 'bad_request' }, 400);

  const { data, error } = await userClient.rpc('call_credentials', {
    p_call: callId,
  });
  if (error) return json({ error: 'forbidden' }, 403);

  const creds = asCredsMap(data);
  const uid = Number(creds?.uid);
  const channel = String(creds?.channel ?? '');
  if (!Number.isFinite(uid) || uid <= 0 || !channel) {
    return json({ error: 'forbidden' }, 403);
  }

  const token = RtcTokenBuilder.buildTokenWithUid(
    appId,
    certificate,
    channel,
    uid,
    RtcRole.PUBLISHER,
    TOKEN_TTL_S,
    TOKEN_TTL_S,
  );

  return json({ token, uid, channel, app_id: appId });
});
