import { billingRequestUser } from "../_shared/billing_http_auth.ts";
import {
  adminClient,
  getGoogleAccessToken,
  googlePublisherRequest,
} from "../_shared/store_billing.ts";
import {
  googleDiagnosticHandler,
  validGoogleDiagnosticConfiguration,
} from "../_shared/google_play_diagnostics.ts";

Deno.serve((request) =>
  googleDiagnosticHandler(request, {
    authenticate: async (req) => {
      const user = await billingRequestUser(req);
      if (!user) return "anonymous";
      if (!user.email_confirmed_at) return "user";
      const result = await adminClient().from("profiles").select("role,status")
        .eq("id", user.id).maybeSingle();
      return !result.error && result.data?.role === "admin" &&
          result.data.status === "active"
        ? "admin"
        : "user";
    },
    credentialsValid: () =>
      validGoogleDiagnosticConfiguration(
        Deno.env.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"),
        Deno.env.get("GOOGLE_PLAY_PACKAGE_NAME"),
      ),
    oauth: async () => {
      await getGoogleAccessToken(true);
    },
    request: googlePublisherRequest,
  })
);
