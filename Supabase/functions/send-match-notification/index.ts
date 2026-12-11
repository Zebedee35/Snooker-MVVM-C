// Supabase Edge Function: send-match-notification
// Deploy this function to Supabase Edge Functions
//
// Deploy command:
// supabase functions deploy send-match-notification --project-ref vlvrwvqgzdxfvotjueml
//
// Required secrets (set in Supabase Dashboard > Edge Functions > Secrets):
// - APNS_KEY_ID: Your Apple Push Notification Key ID
// - APNS_TEAM_ID: Your Apple Developer Team ID
// - APNS_PRIVATE_KEY: Your .p8 file content (base64 encoded)
// - APNS_BUNDLE_ID: Your app's bundle ID (e.g., coders35.Snooker)

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import * as jose from "https://deno.land/x/jose@v4.14.4/index.ts";

// APNs Configuration
const APNS_HOST_PRODUCTION = "api.push.apple.com";
const APNS_HOST_SANDBOX = "api.sandbox.push.apple.com";

interface MatchNotificationPayload {
  match_id: string;
  tournament_id: string;
  tournament_name: string;
  round: string;
  old_status: string;
  new_status: string;
  home_player: string;
  away_player: string;
  home_score: number | null;
  away_score: number | null;
}

// Builds that carry the notif.* strings get keys and let iOS localize on the
// device; older builds get the finished English text they have always had.
// Anything that cannot resolve a key would otherwise display the key itself.
type LocalizedAlert = {
  "title-loc-key": string;
  "loc-key": string;
  "loc-args": string[];
  subtitle?: string;
};

type LegacyAlert = {
  title: string;
  body: string;
  subtitle?: string;
};

interface APNsPayload {
  aps: {
    alert: LocalizedAlert | LegacyAlert;
    sound: string;
    badge?: number;
    "mutable-content"?: number;
    "content-available"?: number;
  };
  match_id?: string;
  tournament_id?: string;
}

// Generate JWT token for APNs authentication
async function generateAPNsToken(): Promise<string> {
  const keyId = Deno.env.get("APNS_KEY_ID")!;
  const teamId = Deno.env.get("APNS_TEAM_ID")!;
  const privateKeyBase64 = Deno.env.get("APNS_PRIVATE_KEY")!;

  // Decode base64 private key
  const privateKeyPem = atob(privateKeyBase64);

  // Import the private key
  const privateKey = await jose.importPKCS8(privateKeyPem, "ES256");

  // Create JWT
  const jwt = await new jose.SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: keyId })
    .setIssuer(teamId)
    .setIssuedAt()
    .sign(privateKey);

  return jwt;
}

// Send push notification to APNs
// Try production first, if it fails with BadDeviceToken, try sandbox
async function sendToAPNs(
  token: string,
  payload: APNsPayload,
  apnsToken: string,
): Promise<{ success: boolean; error?: string }> {
  const bundleId = Deno.env.get("APNS_BUNDLE_ID") || "coders35.Snooker";

  // Try production first (TestFlight & App Store)
  const productionResult = await sendToAPNsEndpoint(
    token,
    payload,
    apnsToken,
    bundleId,
    APNS_HOST_PRODUCTION,
  );

  if (productionResult.success) {
    return productionResult;
  }

  // If production fails with BadDeviceToken, try sandbox (Simulator & Development)
  if (
    productionResult.error?.includes("BadDeviceToken") ||
    productionResult.error?.includes("400")
  ) {
    console.log(
      `Production failed for token, trying sandbox: ${token.substring(0, 10)}...`,
    );
    return await sendToAPNsEndpoint(
      token,
      payload,
      apnsToken,
      bundleId,
      APNS_HOST_SANDBOX,
    );
  }

  return productionResult;
}

// Send to specific APNs endpoint
async function sendToAPNsEndpoint(
  token: string,
  payload: APNsPayload,
  apnsToken: string,
  bundleId: string,
  host: string,
): Promise<{ success: boolean; error?: string }> {
  try {
    const response = await fetch(`https://${host}/3/device/${token}`, {
      method: "POST",
      headers: {
        authorization: `bearer ${apnsToken}`,
        "apns-topic": bundleId,
        "apns-push-type": "alert",
        "apns-priority": "10",
        "apns-expiration": "0",
        "content-type": "application/json",
      },
      body: JSON.stringify(payload),
    });

    if (response.ok) {
      return { success: true };
    } else {
      const errorText = await response.text();
      console.error(
        `APNs error (${host}) for token ${token.substring(0, 10)}...: ${response.status} - ${errorText}`,
      );
      return { success: false, error: `${response.status}: ${errorText}` };
    }
  } catch (error) {
    console.error(`Failed to send to APNs (${host}): ${error}`);
    return { success: false, error: error instanceof Error ? error.message : String(error) };
  }
}

// The first app release whose bundle contains the notif.* strings. Devices
// on anything older cannot resolve a loc-key and would show the raw key, so
// they keep getting pre-translated English.
//
// ⚠️ This MUST be less than or equal to the MARKETING_VERSION of the build
// that ships localization. Versions are "YYYY.MM".
const LOCALIZED_PUSH_MIN_VERSION = "2026.12";

/// True when the install can localize a push itself.
/// Unknown or unparseable versions are treated as old: showing English to a
/// device that could have localized is a cosmetic miss, while showing a raw
/// key to one that cannot is a visible bug.
function supportsLocalizedPush(appVersion: string | null | undefined): boolean {
  if (!appVersion) return false;

  const parse = (v: string) => {
    const [year, month] = v.split(".");
    const y = Number(year), m = Number(month);
    return Number.isFinite(y) && Number.isFinite(m) ? y * 100 + m : null;
  };

  const device = parse(appVersion);
  const minimum = parse(LOCALIZED_PUSH_MIN_VERSION);
  if (device === null || minimum === null) return false;
  return device >= minimum;
}

/// The pieces each notification is built from, independent of how they are
/// then delivered — as keys for the device to localize, or as English text.
function notificationParts(match: MatchNotificationPayload) {
  const scoreText = `${match.home_score ?? 0} - ${match.away_score ?? 0}`;
  // The round arrives as the feed's English ("Semi-Finals"). The app
  // translates it on screen via RoundName, but loc-args are substituted
  // verbatim, so inside a notification it stays as sent.
  const round = match.round;

  switch (match.new_status) {
    case "Break":
      return {
        titleKey: "notif.break.title",
        bodyKey: "notif.break.body",
        args: [match.home_player, scoreText, match.away_player, round],
        title: "🔴 Match on Break",
        body: `${match.home_player} ${scoreText} ${match.away_player}\n${round}`,
      };

    case "Completed":
    case "Finished": {
      const homeScore = match.home_score ?? 0;
      const awayScore = match.away_score ?? 0;
      const winner =
        homeScore > awayScore ? match.home_player : match.away_player;

      return {
        titleKey: "notif.completed.title",
        bodyKey: "notif.completed.body",
        args: [winner, match.home_player, scoreText, match.away_player, round],
        title: "🏆 Match Completed",
        body:
          `${winner} wins!\n${match.home_player} ${scoreText} ` +
          `${match.away_player}\n${round}`,
      };
    }

    default:
      return {
        titleKey: "notif.update.title",
        bodyKey: "notif.update.body",
        args: [match.home_player, scoreText, match.away_player],
        title: "Match Update",
        body: `${match.home_player} ${scoreText} ${match.away_player}`,
      };
  }
}

function buildNotificationPayload(
  match: MatchNotificationPayload,
  localized: boolean,
): APNsPayload {
  const parts = notificationParts(match);

  // The tournament name is data either way, so it is sent as-is.
  const alert: LocalizedAlert | LegacyAlert = localized
    ? {
        "title-loc-key": parts.titleKey,
        "loc-key": parts.bodyKey,
        "loc-args": parts.args,
        subtitle: match.tournament_name,
      }
    : {
        title: parts.title,
        body: parts.body,
        subtitle: match.tournament_name,
      };

  return {
    aps: {
      alert,
      sound: "pool.wav",
      "mutable-content": 1,
    },
    match_id: match.match_id,
    tournament_id: match.tournament_id,
  };
}

serve(async (req) => {
  try {
    // Only accept POST requests
    if (req.method !== "POST") {
      return new Response("Method not allowed", { status: 405 });
    }

    // Parse incoming payload
    const matchData: MatchNotificationPayload = await req.json();
    console.log("Received match notification request:", matchData);

    // Initialize Supabase client
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const supabase = createClient(supabaseUrl, supabaseKey);

    // Get target device tokens based on notification settings.
    //
    // IMPORTANT: PostgREST caps every response at the project's `max_rows`
    // setting (1000 by default). A single .rpc() call therefore silently
    // truncates the audience to the first 1000 devices. We page through the
    // result with .range() so EVERY eligible device is notified, no matter how
    // many there are. (get_notification_targets ORDERs BY token so paging is
    // stable across requests.)
    const PAGE_SIZE = 1000;
    // app_version decides whether this device can localize the push itself.
    const tokens: { token: string; app_version: string | null }[] = [];
    let from = 0;

    while (true) {
      const { data: page, error: tokensError } = await supabase
        .rpc("get_notification_targets", {
          p_tournament_name: matchData.tournament_name,
          p_round_name: matchData.round,
        })
        .range(from, from + PAGE_SIZE - 1);

      if (tokensError) {
        console.error("Error fetching tokens:", tokensError);
        return new Response(JSON.stringify({ error: tokensError.message }), {
          status: 500,
          headers: { "Content-Type": "application/json" },
        });
      }

      if (!page || page.length === 0) break;
      tokens.push(...page);
      if (page.length < PAGE_SIZE) break; // last page
      from += PAGE_SIZE;
    }

    if (tokens.length === 0) {
      console.log("No target tokens found");
      return new Response(JSON.stringify({ message: "No tokens to notify" }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    console.log(`Found ${tokens.length} tokens to notify`);

    // Generate APNs JWT token
    const apnsToken = await generateAPNsToken();

    // Two payloads, picked per device: one for installs that can localize a
    // push themselves, one for older installs that still need English text.
    const localizedPayload = buildNotificationPayload(matchData, true);
    const legacyPayload = buildNotificationPayload(matchData, false);

    // Send notifications in parallel (batch of 100)
    let tokensSent = 0;
    let tokensFailed = 0;
    const batchSize = 100;

    for (let i = 0; i < tokens.length; i += batchSize) {
      const batch = tokens.slice(i, i + batchSize);

      const results = await Promise.all(
        batch.map((t: { token: string; app_version: string | null }) =>
          sendToAPNs(
            t.token,
            supportsLocalizedPush(t.app_version) ? localizedPayload : legacyPayload,
            apnsToken,
          ),
        ),
      );

      results.forEach((result) => {
        if (result.success) {
          tokensSent++;
        } else {
          tokensFailed++;
        }
      });
    }

    // Log notification result
    await supabase.from("notification_logs").insert({
      match_id: matchData.match_id,
      tournament_id: matchData.tournament_id,
      old_status: matchData.old_status,
      new_status: matchData.new_status,
      tokens_sent: tokensSent,
      tokens_failed: tokensFailed,
    });

    console.log(`Notifications sent: ${tokensSent}, failed: ${tokensFailed}`);

    return new Response(
      JSON.stringify({
        success: true,
        tokens_sent: tokensSent,
        tokens_failed: tokensFailed,
      }),
      {
        status: 200,
        headers: { "Content-Type": "application/json" },
      },
    );
  } catch (error) {
    console.error("Edge function error:", error);
    const message = error instanceof Error ? error.message : String(error);
    return new Response(JSON.stringify({ error: message }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});
