import { adminClient, googlePublisherRequest } from "./store_billing.ts";
import { GoogleBilling } from "./google_play_processing.ts";
import { authorizedBillingTestAccount } from "./billing_test_authorization.ts";
import { googlePurchaseDetails } from "./google_play_purchase_details.ts";
import type { GoogleSnapshot } from "./google_play_model.ts";

export function billingRuntime() {
  const db = adminClient();
  const rpc = async (name: string, params: Record<string, unknown>) =>
    await db.rpc(name, params);
  const attestedEmails = new Map<string, string>();
  const authorizeTestUser = (id: string) =>
    authorizedBillingTestAccount(id, {
      ownerId: Deno.env.get("MAPLOV_TEST_OWNER_USER_ID"),
      allowedEmails: Deno.env.get("MAPLOV_TEST_ALLOWED_EMAILS"),
      onVerifiedEmail: (email) => attestedEmails.set(id, email),
      user: async (userId) => {
        const result = await db.auth.admin.getUserById(userId);
        return result.error ? null : result.data.user;
      },
      active: async (userId) => {
        const result = await db.from("profiles").select("status").eq(
          "id",
          userId,
        ).maybeSingle();
        return !result.error && result.data?.status === "active";
      },
    });
  const dependencies = {
    request: googlePublisherRequest,
    rpc,
    authorizeTestUser,
    testEmail: (id: string) => attestedEmails.get(id),
    allowTestPurchases:
      Deno.env.get("GOOGLE_PLAY_ALLOW_TEST_PURCHASES") === "true",
    allowCommercialPurchases:
      Deno.env.get("GOOGLE_PLAY_COMMERCIAL_PURCHASES_ENABLED") === "true",
    observePurchase: async (snapshot: GoogleSnapshot, tokenHash: string) => {
      const details = await googlePurchaseDetails(
        snapshot,
        googlePublisherRequest,
      );
      if (details) {
        await rpc("record_google_play_purchase_details", {
          token_hash_value: tokenHash,
          details_value: details,
        });
      }
    },
  };
  return {
    rpc,
    authorizeTestUser,
    dependencies,
    billing: new GoogleBilling(dependencies),
  };
}

export function googleBilling() {
  return billingRuntime().billing;
}
