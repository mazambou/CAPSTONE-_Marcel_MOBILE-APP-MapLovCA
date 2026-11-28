import {
  billingReadHeaders,
  billingRequestUser,
} from "../_shared/billing_http_auth.ts";
import { billingRuntime } from "../_shared/google_play_runtime.ts";

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: billingReadHeaders });
  }
  if (!["GET", "POST"].includes(request.method)) {
    return new Response("Method not allowed", {
      status: 405,
      headers: billingReadHeaders,
    });
  }
  try {
    const user = await billingRequestUser(request);
    if (!user) {
      return Response.json({ allowed: false }, {
        status: 401,
        headers: billingReadHeaders,
      });
    }
    const runtime = billingRuntime();
    const allowed = runtime.dependencies.allowTestPurchases &&
      await runtime.authorizeTestUser(user.id);
    return Response.json({
      allowed,
      commercialEnabled: runtime.dependencies.allowCommercialPurchases,
    }, { headers: billingReadHeaders });
  } catch (_) {
    return Response.json({ allowed: false }, {
      status: 503,
      headers: billingReadHeaders,
    });
  }
});
