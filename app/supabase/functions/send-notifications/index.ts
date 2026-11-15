import { createClient } from "npm:@supabase/supabase-js@2";
import { JWT } from "npm:google-auth-library@^10";

type PushJob = {
  notification_id: string;
  kind: string;
  title: string;
  entity_id: string;
  conversation_id: string | null;
  device_tokens: string[];
};

function serviceKey(): string {
  const legacy = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  const keys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}") as
    Record<string, string>;
  return keys.default ?? "";
}

function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : "Unknown delivery failure";
}

Deno.serve(async (request) => {
  const cronSecret = Deno.env.get("PUSH_CRON_SECRET");
  if (!cronSecret || request.method !== "POST" ||
      request.headers.get("x-cron-secret") !== cronSecret) {
    return new Response("Unauthorized", { status: 401 });
  }

  const serviceAccountRaw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const key = serviceKey();
  if (!serviceAccountRaw || !supabaseUrl || !key) {
    return new Response("Push service is not configured", { status: 503 });
  }
  const account = JSON.parse(serviceAccountRaw) as {
    project_id: string;
    client_email: string;
    private_key: string;
  };
  const supabase = createClient(supabaseUrl, key, {
    auth: { persistSession: false },
  });
  const { error: reminderError } = await supabase.rpc(
    "enqueue_due_booking_reminders",
  );
  if (reminderError) {
    console.error("Booking reminder enqueue failed", reminderError.message);
    return new Response("Reminder enqueue failed", { status: 500 });
  }

  const { data, error: claimError } = await supabase.rpc(
    "claim_notification_pushes",
    { batch_size: 25 },
  );
  if (claimError) {
    console.error("Push claim failed", claimError.message);
    return new Response("Push claim failed", { status: 500 });
  }
  const jobs = (data ?? []) as PushJob[];
  if (jobs.length === 0) return Response.json({ processed: 0 });

  const jwt = new JWT({
    email: account.client_email,
    key: account.private_key,
    scopes: ["https://www.googleapis.com/auth/firebase.messaging"],
  });
  const credentials = await jwt.authorize();
  if (!credentials.access_token) {
    return new Response("FCM authorization failed", { status: 503 });
  }

  let delivered = 0;
  for (const job of jobs) {
    if (!["announcement", "community_message", "direct_message", "booking_reminder"]
      .includes(job.kind)) {
      const { error: skipError } = await supabase.rpc("complete_notification_push", {
        target_notification_id: job.notification_id,
      });
      if (skipError) {
        console.error("Push skip completion failed", skipError.message);
      }
      continue;
    }
    let deliveryError: string | null = null;
    const successfulTokens: string[] = [];
    const tokens = [...new Set(job.device_tokens)];
    for (const token of tokens) {
      try {
        // Keep private chat text out of the system lock-screen notification.
        const body = job.kind === "booking_reminder"
          ? "Your room booking begins in about 30 minutes."
          : job.kind === "announcement"
          ? "A campus announcement is ready to read."
          : "You have a new message in UniServe.";
        const response = await fetch(
          `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
          {
            method: "POST",
            headers: {
              "Authorization": `Bearer ${credentials.access_token}`,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              message: {
                token,
                notification: { title: job.kind === "booking_reminder" ?
                  "Booking starts soon" : job.kind === "announcement" ?
                  "Campus announcement" : "New message", body },
                data: {
                  notification_id: job.notification_id,
                  kind: job.kind,
                  entity_id: job.entity_id,
                  conversation_id: job.conversation_id ?? "",
                },
                android: { priority: "high" },
              },
            }),
          },
        );
        if (!response.ok) {
          const failure = await response.json().catch(() => ({})) as {
            error?: {
              status?: string;
              details?: Array<{ errorCode?: string }>;
            };
          };
          const tokenError = failure.error?.details?.some((detail) =>
            detail.errorCode === "UNREGISTERED" ||
            detail.errorCode === "INVALID_ARGUMENT"
          );
          if (tokenError || failure.error?.status === "UNREGISTERED") {
            await supabase.from("push_device_tokens").delete().eq("token", token);
            successfulTokens.push(token);
          } else {
            deliveryError = `FCM ${response.status}`;
          }
        } else {
          successfulTokens.push(token);
        }
      } catch (error) {
        deliveryError = errorMessage(error);
      }
    }
    const { error: completeError } = await supabase.rpc(
      "complete_notification_push",
      {
        target_notification_id: job.notification_id,
        delivery_error: deliveryError,
        successful_device_tokens: successfulTokens,
      },
    );
    if (completeError) {
      console.error("Push completion failed", completeError.message);
    } else if (!deliveryError) {
      delivered++;
    }
  }
  return Response.json({ processed: jobs.length, delivered });
});
