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

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  const appId = Deno.env.get('AGORA_APP_ID') ?? '';
  const certificate = Deno.env.get('AGORA_APP_CERTIFICATE') ?? '';
  if (!appId || !certificate) return json({ error: 'agora_not_configured' }, 503);

  const authHeader = req.headers.get('Authorization') ?? '';
  if (!authHeader.toLowerCase().startsWith('bearer ')) {
    return json({ error: 'not_authenticated' }, 401);
  }

  const url = Deno.env.get('SUPABASE_URL') ?? '';
  const anon = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  const userClient = createClient(url, anon, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false },
  });

  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData.user) return json({ error: 'not_authenticated' }, 401);

  const body = await req.json().catch(() => ({}));
  const callId = String(body.call_id ?? '');
  if (!callId) return json({ error: 'bad_request' }, 400);

  const { data, error } = await userClient.rpc('call_credentials', { p_call: callId });
  if (error || !data?.uid || !data?.channel) return json({ error: 'forbidden' }, 403);

  const uid = Number(data.uid);
  const channel = String(data.channel);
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
