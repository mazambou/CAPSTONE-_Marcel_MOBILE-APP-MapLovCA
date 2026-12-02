import {
  googlePurchaseDetails,
  verifiedGoogleMoney,
} from "./google_play_purchase_details.ts";
import { GoogleBilling } from "./google_play_processing.ts";
import type { GoogleSnapshot } from "./google_play_model.ts";
function check(value: unknown, message = "Assertion failed"): asserts value {
  if (!value) throw new Error(message);
}
const snapshot: GoogleSnapshot = {
  kind: "one_time",
  token: "mock-private-token",
  productId: "super_likes_30",
  purchaseOptionId: "super-likes-30",
  status: "active",
  orderId: "GPA.mock",
  quantity: 1,
  refundedQuantity: 0,
  autoRenewEnabled: false,
  environment: "sandbox",
  verifiedAt: "2026-12-01T12:00:00Z",
  needsFinalization: "none",
};
function purchaseBody() {
  return {
    orderId: "GPA.mock",
    purchaseCompletionTime: "2026-12-01T12:00:00Z",
    purchaseStateContext: { purchaseState: "PURCHASED" },
    testPurchaseContext: {},
    acknowledgementState: "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED",
    productLineItem: [{
      productId: "super_likes_30",
      productOfferDetails: {
        purchaseOptionId: "super-likes-30",
        quantity: 1,
        refundableQuantity: 1,
        consumptionState: "CONSUMPTION_STATE_CONSUMED",
      },
    }],
  };
}
function orderBody() {
  return {
    orderId: "GPA.mock",
    purchaseToken: snapshot.token,
    state: "PROCESSED",
    total: { currencyCode: "CAD", units: "9", nanos: 990000000 },
    buyerAddress: { buyerPostcode: "PRIVATE_ADDRESS" },
    lineItems: [{
      productId: "super_likes_30",
      productTitle: "MapLov Super Likes",
      oneTimePurchaseDetails: { quantity: 1 },
    }],
  };
}
Deno.test("display evidence uses GET only and never exposes tokens or buyer details", async () => {
  const calls: RequestInit[] = [];
  const result = await googlePurchaseDetails(snapshot, async (path, init) => {
    calls.push(init!);
    return Response.json(
      path.includes("/orders/") ? orderBody() : purchaseBody(),
    );
  });
  check(calls.length === 2 && calls.every((c) => c.method === "GET"));
  check(result?.financial_state === "verified");
  check(result?.consumption_state === "CONSUMPTION_STATE_CONSUMED");
  check(result?.acknowledgement_state === "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED");
  const text = JSON.stringify(result);
  check(!text.includes(snapshot.token));
  check(!text.includes("PRIVATE_ADDRESS"));
  check((result?.verified_total as Record<string, unknown>).units === "9");
});
Deno.test("missing order permissions leave the amount unavailable without losing consumption evidence", async () => {
  const result = await googlePurchaseDetails(
    snapshot,
    async (path) =>
      path.includes("/orders/")
        ? new Response("", { status: 403 })
        : Response.json(purchaseBody()),
  );
  check(result?.financial_state === "unavailable");
  check(result?.verified_total === undefined);
  check(result?.consumption_state === "CONSUMPTION_STATE_CONSUMED");
  check(result?.financial_http_status === 403);
});
for (const field of ["orderId", "purchaseToken", "productId", "quantity"]) {
  Deno.test("reject mismatched order " + field, async () => {
    const body = orderBody();
    if (field === "orderId") body.orderId = "wrong";
    if (field === "purchaseToken") body.purchaseToken = "wrong";
    if (field === "productId") body.lineItems[0].productId = "super_likes_5";
    if (field === "quantity") {
      body.lineItems[0].oneTimePurchaseDetails.quantity = 2;
    }
    const result = await googlePurchaseDetails(
      snapshot,
      async (path) =>
        Response.json(path.includes("/orders/") ? body : purchaseBody()),
    );
    check(result?.verified_total === undefined);
    check(result?.financial_state === "unavailable");
  });
}
Deno.test("Money preserves provider currency and decimals and accepts explicit zero defaults", () => {
  check(
    verifiedGoogleMoney({ currencyCode: "JPY", units: "321" })?.units === "321",
  );
  check(verifiedGoogleMoney({ currencyCode: "CAD" })?.units === "0");
  for (
    const value of [
      undefined,
      {},
      { currencyCode: "CAD", units: "-1" },
      { currencyCode: "CAD", units: "2", nanos: 1000000000 },
      { currencyCode: "CAD", units: "2", nanos: 0.1 },
      { currencyCode: "CAD", units: 3 },
      { currencyCode: "CAD", units: "1", nanos: null },
    ]
  ) {
    check(verifiedGoogleMoney(value) === null);
  }
});
Deno.test("display enrichment errors do not change the existing durable payment result", async () => {
  const billing = new GoogleBilling({
    allowTestPurchases: true,
    request: async () => {
      throw new Error("unused");
    },
    rpc: async () => ({
      data: {
        tokenHash: "mock-hash",
        finalization: "none",
        entitled: true,
        status: "active",
        purchaseId: "purchase",
      },
      error: null,
    }),
    observePurchase: async () => {
      throw new Error("optional audit is unavailable");
    },
  });
  const result = await billing.apply(snapshot);
  check(
    result.durable && result.verified && result.entitled &&
      !result.finalizationPending,
  );
});
