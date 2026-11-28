import { googleBilling } from "../_shared/google_play_runtime.ts";

// Server job only. No new Google infrastructure is created or configured here.
Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }
  const secret = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!secret || request.headers.get("Authorization") !== `Bearer ${secret}`) {
    return new Response("Unauthorized", { status: 401 });
  }
  try {
    return Response.json(await googleBilling().reconcile());
  } catch (_) {
    return new Response("Reconciliation failed", { status: 503 });
  }
});
