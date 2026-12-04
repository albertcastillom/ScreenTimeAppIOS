import { withSupabase } from "@supabase/server";
import { importPKCS8, SignJWT } from "jose";

type PushEnvironment = "sandbox" | "production";

type FocusRequestRecord = {
  id: string;
  requester_id: string;
  approver_id: string;
  duration_minutes: number;
  status: string;
};

type DatabaseWebhookPayload = {
  type: string;
  table: string;
  schema: string;
  record: { id?: unknown } | null;
};

type PushTokenRecord = {
  device_token: string;
  environment: PushEnvironment;
  bundle_id: string;
};

type APNsResult = {
  delivered: boolean;
  shouldDeleteToken: boolean;
  reason?: string;
};

const jsonHeaders = { "Content-Type": "application/json" };
const encoder = new TextEncoder();
const providerTokenCache = new Map<
  PushEnvironment,
  { token: string; expiresAt: number }
>();

export default {
  fetch: withSupabase({ auth: "none" }, async (request, context) => {
    if (request.method !== "POST") {
      return Response.json(
        { error: "Method not allowed" },
        { status: 405, headers: { Allow: "POST", ...jsonHeaders } },
      );
    }

    const expectedSecret = Deno.env.get("PUSH_WEBHOOK_SECRET");
    if (!expectedSecret) {
      console.error("PUSH_WEBHOOK_SECRET is not configured");
      return Response.json(
        { error: "Server configuration error" },
        { status: 500, headers: jsonHeaders },
      );
    }

    const suppliedSecret = request.headers.get("x-webhook-secret") ?? "";
    if (!constantTimeEqual(suppliedSecret, expectedSecret)) {
      return Response.json(
        { error: "Unauthorized" },
        { status: 401, headers: jsonHeaders },
      );
    }

    let webhook: DatabaseWebhookPayload;
    try {
      webhook = await request.json();
    } catch {
      return Response.json(
        { error: "Invalid JSON body" },
        { status: 400, headers: jsonHeaders },
      );
    }

    const requestID = validatedRequestID(webhook);
    if (!requestID) {
      return Response.json(
        { error: "Expected a focus_requests INSERT payload" },
        { status: 400, headers: jsonHeaders },
      );
    }

    const { data: focusRequest, error: requestError } = await context
      .supabaseAdmin
      .from("focus_requests")
      .select("id, requester_id, approver_id, duration_minutes, status")
      .eq("id", requestID)
      .maybeSingle<FocusRequestRecord>();

    if (requestError) {
      console.error("Could not load focus request", requestError);
      return Response.json(
        { error: "Could not load focus request" },
        { status: 500, headers: jsonHeaders },
      );
    }

    // Never trust the webhook record for notification recipients or content.
    // Re-reading the row also prevents forged calls from targeting arbitrary users.
    if (!focusRequest || focusRequest.status !== "pending") {
      return Response.json(
        { skipped: true, reason: "Focus request is missing or no longer pending" },
        { headers: jsonHeaders },
      );
    }

    const bundleID = requiredEnvironmentVariable("APNS_BUNDLE_ID");
    const [{ data: requesterProfile, error: profileError }, {
      data: pushTokens,
      error: tokensError,
    }] = await Promise.all([
      context.supabaseAdmin
        .from("profiles")
        .select("username")
        .eq("id", focusRequest.requester_id)
        .maybeSingle<{ username: string }>(),
      context.supabaseAdmin
        .from("push_tokens")
        .select("device_token, environment, bundle_id")
        .eq("user_id", focusRequest.approver_id)
        .eq("bundle_id", bundleID)
        .returns<PushTokenRecord[]>(),
    ]);

    if (profileError || tokensError) {
      console.error("Could not load notification data", {
        profileError,
        tokensError,
      });
      return Response.json(
        { error: "Could not load notification data" },
        { status: 500, headers: jsonHeaders },
      );
    }

    if (!pushTokens?.length) {
      return Response.json(
        { delivered: 0, failed: 0, message: "Recipient has no push tokens" },
        { headers: jsonHeaders },
      );
    }

    const username = requesterProfile?.username ?? "A friend";
    const results = await Promise.all(
      pushTokens.map(async (pushToken) => ({
        pushToken,
        result: await sendFocusRequestNotification(
          pushToken,
          focusRequest,
          username,
        ),
      })),
    );

    const expiredTokens = results.filter(
      ({ result }) => result.shouldDeleteToken,
    );
    await Promise.all(
      expiredTokens.map(({ pushToken }) =>
        context.supabaseAdmin
          .from("push_tokens")
          .delete()
          .eq("device_token", pushToken.device_token)
      ),
    );

    const delivered = results.filter(({ result }) => result.delivered).length;
    const failed = results.length - delivered;

    if (failed > 0) {
      console.error("Some APNs deliveries failed", {
        requestID,
        delivered,
        failed,
        reasons: results
          .map(({ result }) => result.reason)
          .filter(Boolean),
      });
    }

    return Response.json(
      { delivered, failed, removedExpiredTokens: expiredTokens.length },
      { headers: jsonHeaders },
    );
  }),
};

function validatedRequestID(payload: DatabaseWebhookPayload): string | null {
  if (
    payload.type.toUpperCase() !== "INSERT" ||
    payload.schema !== "public" ||
    payload.table !== "focus_requests" ||
    typeof payload.record?.id !== "string"
  ) {
    return null;
  }

  return payload.record.id;
}

async function sendFocusRequestNotification(
  pushToken: PushTokenRecord,
  focusRequest: FocusRequestRecord,
  requesterUsername: string,
): Promise<APNsResult> {
  try {
    const providerToken = await providerTokenFor(pushToken.environment);
    const host = pushToken.environment === "sandbox"
      ? "api.sandbox.push.apple.com"
      : "api.push.apple.com";
    const expiration = Math.floor(Date.now() / 1000) + 60 * 60;

    const response = await fetch(
      `https://${host}/3/device/${pushToken.device_token}`,
      {
        method: "POST",
        headers: {
          "authorization": `bearer ${providerToken}`,
          "apns-topic": pushToken.bundle_id,
          "apns-push-type": "alert",
          "apns-priority": "10",
          "apns-expiration": String(expiration),
          "apns-collapse-id": focusRequest.id,
          "content-type": "application/json",
        },
        body: JSON.stringify({
          aps: {
            alert: {
              title: "New focus request",
              body:
                `${requesterUsername} asked you to approve a ${focusRequest.duration_minutes}-minute session.`,
            },
            sound: "default",
            "thread-id": "focus-requests",
          },
          type: "focus_request",
          request_id: focusRequest.id,
        }),
      },
    );

    if (response.ok) {
      return { delivered: true, shouldDeleteToken: false };
    }

    const errorBody = await response.json().catch(() => ({}));
    const reason = typeof errorBody?.reason === "string"
      ? errorBody.reason
      : `HTTP ${response.status}`;

    return {
      delivered: false,
      shouldDeleteToken: response.status === 410,
      reason,
    };
  } catch (error) {
    return {
      delivered: false,
      shouldDeleteToken: false,
      reason: error instanceof Error ? error.message : "Unknown APNs error",
    };
  }
}

async function providerTokenFor(
  environment: PushEnvironment,
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const cached = providerTokenCache.get(environment);
  if (cached && cached.expiresAt > now) {
    return cached.token;
  }

  const prefix = environment === "sandbox" ? "SANDBOX" : "PRODUCTION";
  const keyID = requiredEnvironmentVariable(`APNS_${prefix}_KEY_ID`);
  const privateKeyPEM = requiredEnvironmentVariable(
    `APNS_${prefix}_PRIVATE_KEY`,
  ).replaceAll("\\n", "\n");
  const teamID = requiredEnvironmentVariable("APNS_TEAM_ID");
  const signingKey = await importPKCS8(privateKeyPEM, "ES256");
  const token = await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: keyID })
    .setIssuer(teamID)
    .setIssuedAt(now)
    .sign(signingKey);

  // Apple accepts provider tokens for one hour. Refresh after 50 minutes.
  providerTokenCache.set(environment, {
    token,
    expiresAt: now + 50 * 60,
  });
  return token;
}

function requiredEnvironmentVariable(name: string): string {
  const value = Deno.env.get(name)?.trim();
  if (!value) {
    throw new Error(`${name} is not configured`);
  }
  return value;
}

function constantTimeEqual(left: string, right: string): boolean {
  const leftBytes = encoder.encode(left);
  const rightBytes = encoder.encode(right);
  let difference = leftBytes.length ^ rightBytes.length;
  const length = Math.max(leftBytes.length, rightBytes.length);

  for (let index = 0; index < length; index += 1) {
    difference |= (leftBytes[index] ?? 0) ^ (rightBytes[index] ?? 0);
  }

  return difference === 0;
}
