// Push notifications (logic.md 10). Called by database triggers with the shared secret:
//   { message_id }                        a new chat message
//   { kind: 'friend_request', id }        someone asked to be your friend
//   { kind: 'friend_accepted', id }       someone accepted your request
//   { kind: 'room_invite', id }           a friend invited you to a room
// Sends FCM HTTP v1 messages and removes tokens FCM reports as dead.
// Secrets: PUSH_WEBHOOK_SECRET (must match Vault 'push_webhook_secret'),
//          FCM_SERVICE_ACCOUNT (service account JSON, as a string).
import { createClient } from 'npm:@supabase/supabase-js@2';

// A member counts as "looking at the room" only this long after the app last said so.
// Heartbeat is every 20 s; keep this just above that. Longer windows delayed pushes when
// the app was swiped away before mark_away landed.
const PRESENCE_FRESH_S = 25;

const admin = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { persistSession: false } },
);

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

function base64url(input: ArrayBuffer | Uint8Array | string): string {
  const bytes =
    typeof input === 'string'
      ? new TextEncoder().encode(input)
      : input instanceof Uint8Array
        ? input
        : new Uint8Array(input);
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/** OAuth access token for FCM from the service account (JWT bearer grant). */
async function fcmAccessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = base64url(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    }),
  );
  const pem = sa.private_key.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    'pkcs8',
    der,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(`${header}.${claims}`),
  );
  const assertion = `${header}.${claims}.${base64url(sig)}`;
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  if (!res.ok) throw new Error(`fcm token ${res.status}`);
  return (await res.json()).access_token as string;
}

type Note = { title: string; body: string; tag: string; data: Record<string, string> };

/** Sends [note(token owner)] to every token of [userIds]. Returns counts. */
async function deliver(userIds: string[], note: (userId: string) => Note) {
  if (userIds.length === 0) return { sent: 0, removed: 0, tokens: 0 };

  const { data: tokens } = await admin.from('device_tokens').select('token, user_id').in('user_id', userIds);
  if (!tokens || tokens.length === 0) return { sent: 0, removed: 0, tokens: 0 };

  const sa = JSON.parse(Deno.env.get('FCM_SERVICE_ACCOUNT') ?? '{}');
  if (!sa.client_email) throw new Error('fcm_not_configured');
  const accessToken = await fcmAccessToken(sa);

  let sent = 0;
  const dead: string[] = [];
  await Promise.all(
    tokens.map(async (t) => {
      const n = note(t.user_id);
      const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${accessToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          message: {
            token: t.token,
            // Data only. Android starts the app so it can save the message, then the
            // app posts the banner. A notification payload would show the banner and
            // leave the text on the server until the room is opened.
            data: {
              ...n.data,
              title: n.title,
              body: n.body,
              tag: n.tag,
            },
            android: { priority: 'HIGH' },
          },
        }),
      });
      if (res.ok) {
        sent++;
      } else {
        const err = await res.json().catch(() => ({}));
        const code = err?.error?.details?.[0]?.errorCode ?? err?.error?.status ?? '';
        console.log('fcm send failed', res.status, code);
        if (code === 'UNREGISTERED' || code === 'INVALID_ARGUMENT' || res.status === 404) {
          dead.push(t.token);
        }
      }
    }),
  );

  if (dead.length > 0) await admin.from('device_tokens').delete().in('token', dead);
  return { sent, removed: dead.length, tokens: tokens.length };
}

const formatCode = (code: unknown) => String(code).replace(/(\d{3})(\d{3})/, '$1 $2');

async function pushSocial(kind: string, id: string) {
  if (kind === 'room_invite') {
    const { data: inv } = await admin
      .from('room_invites')
      .select('id, room_id, inviter, invitee')
      .eq('id', id)
      .maybeSingle();
    if (!inv) return { sent: 0 };
    const [{ data: who }, { data: room }] = await Promise.all([
      admin.from('profiles').select('name').eq('id', inv.inviter).maybeSingle(),
      admin.from('rooms').select('code').eq('id', inv.room_id).maybeSingle(),
    ]);
    return deliver([inv.invitee], () => ({
      title: 'Room invite',
      body: `${who?.name ?? 'A friend'} invited you to Room ${formatCode(room?.code ?? '')}`,
      tag: `invite_${inv.id}`,
      data: { type: 'room_invite', invite_id: inv.id },
    }));
  }

  const { data: fr } = await admin
    .from('friendships')
    .select('id, requester, addressee')
    .eq('id', id)
    .maybeSingle();
  if (!fr) return { sent: 0 };

  if (kind === 'friend_request') {
    const { data: who } = await admin.from('profiles').select('name').eq('id', fr.requester).maybeSingle();
    return deliver([fr.addressee], () => ({
      title: 'Friend request',
      body: `${who?.name ?? 'Someone'} wants to be your friend`,
      tag: `friend_${fr.id}`,
      data: { type: 'friend_request', friendship_id: fr.id },
    }));
  }

  const { data: who } = await admin.from('profiles').select('name').eq('id', fr.addressee).maybeSingle();
  return deliver([fr.requester], () => ({
    title: 'Friend request accepted',
    body: `${who?.name ?? 'Someone'} is now your friend`,
    tag: `friend_${fr.id}`,
    data: { type: 'friend_accepted', friendship_id: fr.id },
  }));
}

async function pushMessage(messageId: string) {
  const { data: msg } = await admin
    .from('messages')
    .select('id, room_id, user_id, text, kind, ttl, type')
    .eq('id', messageId)
    .maybeSingle();
  if (!msg || msg.kind !== 'user') return { sent: 0, reason: 'no_message' };

  const [{ data: sender }, { data: room }, { data: members }] = await Promise.all([
    admin.from('profiles').select('name').eq('id', msg.user_id).maybeSingle(),
    admin.from('rooms').select('code').eq('id', msg.room_id).maybeSingle(),
    admin.from('room_members').select('user_id, muted, last_seen_at').eq('room_id', msg.room_id),
  ]);
  if (!room || !members) return { sent: 0, reason: 'no_room' };

  // Recipients: not the sender, not muted, not looking at the room right now (logic.md 10.1).
  const freshCutoff = Date.now() - PRESENCE_FRESH_S * 1000;
  const recipients = members
    .filter((m) => m.user_id !== msg.user_id)
    .filter((m) => !m.muted)
    .filter((m) => !m.last_seen_at || new Date(m.last_seen_at).getTime() < freshCutoff)
    .map((m) => m.user_id);
  if (recipients.length === 0) return { sent: 0, reason: 'all_present_or_muted' };

  const senderName = sender?.name ?? 'Someone';
  const roomLabel = `Room ${formatCode(room.code)}`;
  const group = members.filter((m) => m.user_id !== msg.user_id).length > 1;
  const kind = (msg as { type?: string }).type;
  const raw = String(msg.text ?? '');
  const preview = msg.ttl
    ? 'New message'
    : kind === 'image'
      ? 'Photo'
      : kind === 'voice'
        ? 'Voice message'
        : kind === 'file'
          ? 'File'
          : raw.slice(0, 160);
  const title = group ? roomLabel : senderName;
  const bodyFor = (count: number) => {
    if (count > 1 && msg.ttl) return `${count} new messages`;
    if (group) {
      return count > 1 ? `${senderName}: ${count} new messages` : `${senderName}: ${preview}`;
    }
    return count > 1 ? `${count} new messages` : preview;
  };

  // Unread user messages per recipient in this room, including the one just sent (ux.md 13).
  const { data: unreadRows } = await admin
    .from('message_receipts')
    .select('user_id, messages!inner(room_id, kind)')
    .in('user_id', recipients)
    .is('read_at', null)
    .eq('messages.room_id', msg.room_id)
    .eq('messages.kind', 'user');
  const unreadByUser = new Map<string, number>();
  for (const row of unreadRows ?? []) {
    unreadByUser.set(row.user_id, (unreadByUser.get(row.user_id) ?? 0) + 1);
  }

  return deliver(recipients, (userId) => ({
    title,
    body: bodyFor(Math.max(1, unreadByUser.get(userId) ?? 1)),
    tag: msg.room_id,
    data: {
      type: 'message',
      room_id: msg.room_id,
      message_id: msg.id,
      sender_name: senderName,
      room_label: roomLabel,
    },
  }));
}

async function pushCall(callId: string, userId: string) {
  if (!userId) return { sent: 0 };
  const { data: call } = await admin
    .from('calls')
    .select('id, room_id, kind, status, started_by')
    .eq('id', callId)
    .maybeSingle();
  if (!call || call.status === 'ended') return { sent: 0, reason: 'ended' };

  const [{ data: who }, { data: room }] = await Promise.all([
    admin.from('profiles').select('name').eq('id', call.started_by).maybeSingle(),
    admin.from('rooms').select('code').eq('id', call.room_id).maybeSingle(),
  ]);
  const video = call.kind === 'video';
  const caller = who?.name ?? 'Someone';
  return deliver([userId], () => ({
    title: caller,
    body: video ? 'Incoming video call' : 'Incoming voice call',
    tag: `call_${call.id}`,
    data: {
      type: 'call',
      call_id: call.id,
      room_id: call.room_id,
      kind: call.kind,
      sender_name: caller,
    },
  }));
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  if (req.headers.get('x-push-secret') !== Deno.env.get('PUSH_WEBHOOK_SECRET')) {
    return json({ error: 'unauthorized' }, 401);
  }

  const body = await req.json().catch(() => ({}));
  try {
    let result: Record<string, unknown>;
    if (body.kind === 'call' && body.id && body.user_id) {
      result = await pushCall(String(body.id), String(body.user_id));
    } else if (body.kind && body.id) {
      result = await pushSocial(String(body.kind), String(body.id));
    } else if (body.message_id) {
      result = await pushMessage(String(body.message_id));
    } else {
      return json({ error: 'bad_request' }, 400);
    }
    console.log('push', body.kind ?? 'message', JSON.stringify(result));
    return json(result);
  } catch (error) {
    console.log('push failed', String(error));
    const message = String(error);
    return json({ error: message }, message.includes('fcm_not_configured') ? 503 : 500);
  }
});
