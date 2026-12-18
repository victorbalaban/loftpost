// Loftpost Web Push Edge Function (Pure Web Push + VAPID, zero FCM)
// Sends generic, content-free landing notifications and prunes 410 Gone endpoints.

import * as webpush from "@negrel/webpush";
import { createClient } from "@supabase/supabase-js";

interface PushSubscriptionRow {
  id: string;
  user_id: string;
  endpoint: string;
  p256dh: string;
  auth_secret: string;
}

function base64UrlToBytes(input: string): Uint8Array {
  const padded = input.replace(/-/g, "+").replace(/_/g, "/") +
    "=".repeat((4 - (input.length % 4)) % 4);
  const bin = atob(padded);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) {
    out[i] = bin.charCodeAt(i);
  }
  return out;
}

function bytesToBase64Url(bytes: Uint8Array): string {
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function exportedKeysFromEnv(): webpush.ExportedVapidKeys {
  const jsonEnv = Deno.env.get("VAPID_KEYS_JSON");
  if (jsonEnv) {
    return JSON.parse(jsonEnv) as webpush.ExportedVapidKeys;
  }

  const pubB64 = Deno.env.get("VAPID_PUBLIC_KEY");
  const privB64 = Deno.env.get("VAPID_PRIVATE_KEY");
  if (!pubB64 || !privB64) {
    throw new Error(
      "Missing VAPID keys. Set VAPID_KEYS_JSON or VAPID_PUBLIC_KEY + VAPID_PRIVATE_KEY.",
    );
  }

  const pubBytes = base64UrlToBytes(pubB64.trim());
  if (pubBytes.length !== 65 || pubBytes[0] !== 0x04) {
    throw new Error(
      "VAPID_PUBLIC_KEY must be an uncompressed 65-byte P-256 point (base64url).",
    );
  }

  const x = bytesToBase64Url(pubBytes.slice(1, 33));
  const y = bytesToBase64Url(pubBytes.slice(33, 65));
  const d = privB64.trim();

  return {
    publicKey: { kty: "EC", crv: "P-256", x, y, ext: true },
    privateKey: { kty: "EC", crv: "P-256", x, y, d, ext: true },
  };
}

async function timingSafeEqualStr(a: string, b: string): Promise<boolean> {
  const enc = new TextEncoder();
  const keyData = crypto.getRandomValues(new Uint8Array(32));
  const key = await crypto.subtle.importKey(
    "raw",
    keyData,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const [sigA, sigB] = await Promise.all([
    crypto.subtle.sign("HMAC", key, enc.encode(a)),
    crypto.subtle.sign("HMAC", key, enc.encode(b)),
  ]);
  const bytesA = new Uint8Array(sigA);
  const bytesB = new Uint8Array(sigB);
  let diff = 0;
  for (let i = 0; i < bytesA.length; i++) {
    diff |= bytesA[i] ^ bytesB[i];
  }
  return diff === 0;
}

async function isAuthorized(
  req: Request,
  serviceRoleKey: string,
): Promise<boolean> {
  const cronSecret = Deno.env.get("CRON_SHARED_SECRET");
  const reqCronSecret = req.headers.get("x-cron-secret");
  if (cronSecret && reqCronSecret && await timingSafeEqualStr(reqCronSecret, cronSecret)) {
    return true;
  }

  const authHeader = req.headers.get("authorization") ?? "";
  if (await timingSafeEqualStr(authHeader, `Bearer ${serviceRoleKey}`)) {
    return true;
  }
  return false;
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405,
      headers: { "Content-Type": "application/json" },
    });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return new Response(
      JSON.stringify({ error: "Missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY" }),
      { status: 500, headers: { "Content-Type": "application/json" } },
    );
  }

  if (!(await isAuthorized(req, serviceRoleKey))) {
    return new Response(JSON.stringify({ error: "Unauthorized" }), {
      status: 401,
      headers: { "Content-Type": "application/json" },
    });
  }

  try {
    const supabase = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });

    let recipientIds: string[] = [];
    let friendRequestRecipientIds: string[] = [];
    let hasBody = false;
    try {
      const body = await req.json();
      hasBody = true;
      if (Array.isArray(body?.recipient_ids)) {
        recipientIds = body.recipient_ids.filter(
          (id: unknown): id is string => typeof id === "string" && id.length > 0,
        );
      }
      if (Array.isArray(body?.friend_request_recipient_ids)) {
        friendRequestRecipientIds = body.friend_request_recipient_ids.filter(
          (id: unknown): id is string => typeof id === "string" && id.length > 0,
        );
      }
    } catch {
      // Empty body allowed when invoked directly as a sweep fallback.
    }

    // Fallback sweep if invoked without pre-claimed recipient_ids.
    if (!hasBody || (recipientIds.length === 0 && friendRequestRecipientIds.length === 0)) {
      const nowIso = new Date().toISOString();
      const { data: dueRows, error: dueErr } = await supabase
        .from("messages")
        .select("id, recipient_id")
        .lte("deliver_at", nowIso)
        .eq("notified", false)
        .limit(500);

      if (dueErr) throw dueErr;
      if (dueRows && dueRows.length > 0) {
        const ids = dueRows.map((r) => r.id as string);
        const { error: updErr } = await supabase
          .from("messages")
          .update({ notified: true })
          .in("id", ids);
        if (updErr) throw updErr;

        recipientIds = [...new Set(dueRows.map((r) => r.recipient_id as string))];
      }

      const { data: dueFriends, error: friendErr } = await supabase
        .from("friendships")
        .select("id, addressee_id")
        .eq("status", "pending")
        .eq("notified", false)
        .limit(500);

      if (friendErr) throw friendErr;
      if (dueFriends && dueFriends.length > 0) {
        const ids = dueFriends.map((r) => r.id as string);
        const { error: updFriendErr } = await supabase
          .from("friendships")
          .update({ notified: true })
          .in("id", ids);
        if (updFriendErr) throw updFriendErr;

        friendRequestRecipientIds = [
          ...new Set(dueFriends.map((r) => r.addressee_id as string)),
        ];
      }
    }

    const allRecipientIds = [...new Set([...recipientIds, ...friendRequestRecipientIds])];
    if (allRecipientIds.length === 0) {
      return new Response(
        JSON.stringify({ recipients: 0, sent: 0, deleted_gone: 0, failed: 0 }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      );
    }

    const { data: subs, error: subErr } = await supabase
      .from("push_subscriptions")
      .select("id, user_id, endpoint, p256dh, auth_secret")
      .in("user_id", allRecipientIds);

    if (subErr) throw subErr;
    const rows = (subs ?? []) as PushSubscriptionRow[];
    if (rows.length === 0) {
      return new Response(
        JSON.stringify({
          recipients: allRecipientIds.length,
          sent: 0,
          deleted_gone: 0,
          failed: 0,
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      );
    }

    const vapidKeys = await webpush.importVapidKeys(exportedKeysFromEnv());
    const contactInformation =
      Deno.env.get("VAPID_SUBJECT") ?? "mailto:pigeons@loftpost.invalid";
    const appServer = await webpush.ApplicationServer.new({
      contactInformation,
      vapidKeys,
    });

    // Generic, zero-metadata/zero-plaintext Web Push payloads
    const pigeonPayload = JSON.stringify({
      title: "Loftpost",
      body: "Your pigeon has landed!",
      url: "./#/messages",
      route: "/messages",
      tag: "pigeon-landing",
    });
    const friendRequestPayload = JSON.stringify({
      title: "Loftpost",
      body: "You have a new friend request!",
      url: "./#/profile",
      route: "/profile",
      tag: "friend-request",
    });

    const pigeonSet = new Set(recipientIds);
    const friendSet = new Set(friendRequestRecipientIds);

    let sent = 0;
    let deletedGone = 0;
    let failed = 0;

    const deliverForRow = async (row: PushSubscriptionRow) => {
      if (!row.endpoint.startsWith("https://")) return;

      const payloads: string[] = [];
      if (pigeonSet.has(row.user_id)) payloads.push(pigeonPayload);
      if (friendSet.has(row.user_id)) payloads.push(friendRequestPayload);

      const subscriber = appServer.subscribe({
        endpoint: row.endpoint,
        keys: {
          p256dh: row.p256dh,
          auth: row.auth_secret,
        },
      });

      for (const payload of payloads) {
        try {
          await subscriber.pushTextMessage(payload, { ttl: 3600 });
          sent++;
        } catch (err) {
          const isGoneError =
            err instanceof webpush.PushMessageError && err.isGone();
          const statusMatch =
            err instanceof webpush.PushMessageError &&
            (err.response.status === 404 || err.response.status === 410);

          if (isGoneError || statusMatch) {
            await supabase.from("push_subscriptions").delete().eq("id", row.id);
            deletedGone++;
            break;
          } else {
            console.error(`Web Push failed for subscription ${row.id}:`, err);
            failed++;
          }
        }
      }
    };

    const batchSize = 10;
    for (let i = 0; i < rows.length; i += batchSize) {
      await Promise.allSettled(rows.slice(i, i + batchSize).map(deliverForRow));
    }

    return new Response(
      JSON.stringify({
        recipients: allRecipientIds.length,
        sent,
        deleted_gone: deletedGone,
        failed,
      }),
      { status: 200, headers: { "Content-Type": "application/json" } },
    );
  } catch (err) {
    console.error("send-push error:", err);
    return new Response(
      JSON.stringify({ error: "Internal server error" }),
      { status: 500, headers: { "Content-Type": "application/json" } },
    );
  }
});
