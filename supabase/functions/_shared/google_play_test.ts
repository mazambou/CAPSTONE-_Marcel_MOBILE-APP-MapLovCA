import {
  deepStrictEqual as equal,
  rejects,
  strictEqual as is,
  throws,
} from "node:assert/strict";
import { generateKeyPair, SignJWT } from "npm:jose@6.1.0";
import {
  googleBasePlan,
  googleOneTimeProducts,
} from "./google_play_catalog.ts";
import {
  googleEventType,
  googleStatus,
  parseGoogleOneTime,
  parseGoogleSubscription,
} from "./google_play_model.ts";
import { GoogleBilling } from "./google_play_processing.ts";
import {
  decodeGoogleEnvelope,
  googlePushConfiguration as config,
  googlePushHandler,
  verifyGooglePush,
} from "./google_play_push.ts";
import { storeVerificationHandler } from "./store_verification_http.ts";

const expiry = "2035-01-01T00:00:00Z";
function subscription(
  product = "maplov_premium_plus",
  base = "plus-monthly",
  state = "SUBSCRIPTION_STATE_ACTIVE",
) {
  return {
    subscriptionState: state,
    startTime: "2026-01-01T00:00:00Z",
    acknowledgementState: "ACKNOWLEDGEMENT_STATE_PENDING",
    externalAccountIdentifiers: {
      obfuscatedExternalAccountId: "mock-account-hash",
    },
    lineItems: [{
      productId: product,
      expiryTime: expiry,
      latestSuccessfulOrderId: "mock-order",
      offerDetails: { basePlanId: base },
      ...(base.includes("-prepaid-")
        ? { prepaidPlan: {} }
        : { autoRenewingPlan: { autoRenewEnabled: true } }),
    }],
  };
}
function oneTime(
  product = "super_likes_5",
  state = "PURCHASED",
  quantity = 1,
  refundable = quantity,
) {
  return {
    purchaseStateContext: { purchaseState: state },
    purchaseCompletionTime: "2026-01-01T00:00:00Z",
    orderId: "mock-order",
    obfuscatedExternalAccountId: "mock-account-hash",
    productLineItem: [{
      productId: product,
      productOfferDetails: {
        purchaseOptionId: googleOneTimeProducts[product].optionId,
        quantity,
        refundableQuantity: refundable,
        consumptionState: "CONSUMPTION_STATE_YET_TO_BE_CONSUMED",
      },
    }],
  };
}
function envelope(notification: Record<string, unknown>) {
  return {
    subscription: config.subscription,
    message: {
      messageId: "mock-message",
      data: btoa(
        JSON.stringify({ packageName: config.packageName, ...notification }),
      ),
    },
  };
}

for (
  const [tier, product] of [["plus", "maplov_premium_plus"], [
    "vip",
    "maplov_premium_vip",
  ], ["platinum", "maplov_platinum"]]
) {
  for (
    const period of [
      "monthly",
      "quarterly",
      "semiannual",
      "yearly",
      "prepaid-1m",
      "prepaid-3m",
      "prepaid-6m",
      "prepaid-12m",
    ]
  ) {
    Deno.test(`verified subscription ${tier}-${period}`, () => {
      const parsed = parseGoogleSubscription(
        subscription(product, `${tier}-${period}`),
        "mock-token",
        product,
      );
      is(parsed.tier, tier);
      is(parsed.basePlanId, `${tier}-${period}`);
      is(Date.parse(parsed.periodEnd!), Date.parse(expiry));
      is(parsed.autoRenewEnabled, !period.startsWith("prepaid"));
      is(parsed.needsFinalization, "acknowledge");
    });
  }
}
for (const product of Object.keys(googleOneTimeProducts)) {
  Deno.test(`verified repeatable product ${product}`, () => {
    const parsed = parseGoogleOneTime(
      oneTime(product, "PURCHASED", 3),
      "mock-token",
    );
    is(parsed.productId, product);
    is(parsed.quantity, 3);
    is(parsed.refundedQuantity, 0);
    is(parsed.needsFinalization, "consume");
  });
}
Deno.test("wrong product, base plan, option and quantity fail closed", () => {
  throws(() =>
    parseGoogleSubscription(subscription(), "mock-token", "maplov_platinum")
  );
  throws(() => googleBasePlan("maplov_premium_plus", "vip-monthly"));
  const invalid = oneTime();
  invalid.productLineItem[0].productOfferDetails.purchaseOptionId = "wrong";
  throws(() => parseGoogleOneTime(invalid, "mock-token"));
  throws(() =>
    parseGoogleOneTime(
      oneTime("super_likes_5", "PURCHASED", 2, 3),
      "mock-token",
    )
  );
  throws(() =>
    parseGoogleOneTime(oneTime("super_likes_5", "PURCHASED", 0), "mock-token")
  );
});
Deno.test("legacy identifiers remain valid", () => {
  is(googleBasePlan("maplov_elite_monthly", undefined).tier, "vip");
  is(googleBasePlan("maplov_vip_monthly", undefined).tier, "vip");
  is(googleBasePlan("maplov_plus_monthly", undefined).tier, "plus");
});
Deno.test("lifecycle states, grace, prepaid and unknown event mappings", () => {
  is(googleStatus("SUBSCRIPTION_STATE_PENDING"), "pending");
  is(googleStatus("SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED"), "expired");
  is(googleStatus("SUBSCRIPTION_STATE_IN_GRACE_PERIOD", expiry), "active");
  is(googleStatus("SUBSCRIPTION_STATE_ON_HOLD"), "past_due");
  is(googleStatus("SUBSCRIPTION_STATE_PAUSED"), "past_due");
  is(googleStatus("SUBSCRIPTION_STATE_CANCELED", expiry), "cancelled");
  is(
    googleStatus("SUBSCRIPTION_STATE_CANCELED", "2000-01-01T00:00:00Z"),
    "expired",
  );
  is(googleEventType(999), null);
  is(googleEventType(9), "reconcile");
  is(googleEventType(21), "reconcile");
  throws(() => googleStatus("SURPRISE"));
  is(
    parseGoogleOneTime(oneTime("super_likes_5", "PENDING"), "mock-token")
      .status,
    "pending",
  );
  is(
    parseGoogleOneTime(oneTime("super_likes_5", "CANCELLED"), "mock-token")
      .status,
    "refunded",
  );
  is(
    parseGoogleOneTime(
      oneTime("super_likes_5", "PURCHASED", 3, 1),
      "mock-token",
    ).refundedQuantity,
    2,
  );
});

function harness(
  options: {
    databaseFail?: boolean;
    finalizationFail?: boolean;
    testPurchase?: boolean;
  } = {},
) {
  const operations: string[] = [];
  const billing = new GoogleBilling({
    allowTestPurchases: false,
    request: (path, init) => {
      operations.push(init?.method === "POST" ? "finalize" : "verify");
      if (init?.method === "POST") {
        if (options.finalizationFail) {
          return Promise.reject(new Error("network disconnected"));
        }
        return Promise.resolve(new Response(null, { status: 204 }));
      }
      const body = path.includes("productsv2") ? oneTime() : subscription();
      return Promise.resolve(
        Response.json({
          ...body,
          ...(options.testPurchase ? { testPurchase: {} } : {}),
        }),
      );
    },
    rpc: (name, params) => {
      operations.push(name);
      if (name === "apply_google_play_purchase") {
        if ((params.snapshot_value as any).environment === 'sandbox' && params.test_authorized_value !== true) {
          return Promise.resolve({data:null,error:{code:'42501',message:'GOOGLE_TEST_ACCOUNT_NOT_ALLOWED'}});
        }
        return Promise.resolve(
          options.databaseFail
            ? { data: null, error: new Error("transaction rolled back") }
            : {
              data: {
                tokenHash: "mock-hash",
                applied: true,
                entitled: true,
                status: "active",
                finalization: (params.snapshot_value as any).needsFinalization,
              },
              error: null,
            },
        );
      }
      return Promise.resolve({ data: null, error: null });
    },
  });
  return { billing, operations };
}
Deno.test("provider finalization happens only after durable commit", async () => {
  const { billing, operations } = harness();
  const result = await billing.purchase(
    "mock-token",
    "subscription",
    "maplov_premium_plus",
    "mock-user",
  );
  equal(operations, [
    "verify",
    "apply_google_play_purchase",
    "finalize",
    "google_play_finalization_result",
  ]);
  is(result.entitled, true);
  is(result.finalizationPending, false);
});
Deno.test("database failure never acknowledges or consumes a purchase", async () => {
  const { billing, operations } = harness({ databaseFail: true });
  await rejects(() =>
    billing.purchase("mock-token", "one_time", "super_likes_5", "mock-user")
  );
  equal(operations, ["verify", "apply_google_play_purchase"]);
});
Deno.test("lost acknowledgement and consumption retain durable retry state", async () => {
  for (const kind of ["subscription", "one_time"] as const) {
    const { billing, operations } = harness({ finalizationFail: true });
    const result = await billing.purchase(
      "mock-token",
      kind,
      kind === "subscription" ? "maplov_premium_plus" : "super_likes_5",
      "mock-user",
    );
    is(result.durable, true);
    is(result.finalizationPending, true);
    is(operations.at(-1), "google_play_finalization_result");
  }
});
Deno.test("test purchases are separated and disabled unless explicitly configured", async () => {
  const { billing } = harness({ testPurchase: true });
  await rejects(() => billing.purchase("mock-token", "subscription"));
});
Deno.test("unknown RTDN code is durable review, not a plan change", async () => {
  const { billing, operations } = harness();
  is(
    (await billing.notification("mock-message", {
      subscriptionNotification: {
        notificationType: 999,
        purchaseToken: "mock-token",
      },
    })).review,
    true,
  );
  equal(operations, ["google_play_inbox_record", "google_play_inbox_record"]);
});
Deno.test("real notification network/database failure requests retry", async () => {
  const { billing, operations } = harness({ databaseFail: true });
  await rejects(() =>
    billing.notification("mock-message", {
      subscriptionNotification: {
        notificationType: 2,
        purchaseToken: "mock-token",
      },
    })
  );
  is(operations.at(-1), "google_play_inbox_record");
});
Deno.test("test, one-time and voided RTDN variants are processed", async () => {
  const a = harness();
  await a.billing.notification("mock-test", { testNotification: {} });
  equal(a.operations, ["google_play_inbox_record", "google_play_inbox_record"]);
  const b = harness();
  await b.billing.notification("mock-product", {
    oneTimeProductNotification: {
      notificationType: 1,
      purchaseToken: "mock-token",
      sku: "super_likes_5",
    },
  });
  is(b.operations.includes("verify"), true);
  const c = harness();
  await c.billing.notification("mock-void", {
    voidedPurchaseNotification: {
      purchaseToken: "mock-token",
      productType: 2,
      orderId: "mock-order",
    },
  });
  is(c.operations.includes("verify"), true);
});

Deno.test("RS256 Google JWT: signature, issuer, audience and service account", async () => {
  // Ephemeral mock key pair, not a Google service-account private key.
  const keys = await generateKeyPair("RS256");
  const jwt = async (
    audience: string,
    email: string,
    issuer = "https://accounts.google.com",
  ) =>
    new SignJWT({ email, email_verified: true })
      .setProtectedHeader({ alg: "RS256" }).setIssuer(issuer).setAudience(
        audience,
      ).setIssuedAt().setExpirationTime("5m").sign(keys.privateKey);
  const request = (token: string) =>
    new Request("https://local.test", {
      headers: { Authorization: `Bearer ${token}` },
    });
  const key = async () => keys.publicKey;
  is(
    await verifyGooglePush(
      request(await jwt(config.audience, config.email)),
      key,
    ),
    200,
  );
  is(
    await verifyGooglePush(request(await jwt("wrong", config.email)), key),
    401,
  );
  is(
    await verifyGooglePush(
      request(await jwt(config.audience, "wrong@example.test")),
      key,
    ),
    403,
  );
  is(
    await verifyGooglePush(
      request(await jwt(config.audience, config.email, "https://evil.test")),
      key,
    ),
    401,
  );
  is(await verifyGooglePush(request("invalid-jwt"), key), 401);
});
Deno.test("package and Pub/Sub subscription are verified independently", () => {
  is(
    decodeGoogleEnvelope(envelope({ testNotification: {} })).messageId,
    "mock-message",
  );
  throws(() =>
    decodeGoogleEnvelope({
      ...envelope({ testNotification: {} }),
      subscription: "wrong",
    })
  );
  throws(() =>
    decodeGoogleEnvelope(
      envelope({ packageName: "other.app", testNotification: {} }),
    )
  );
  throws(() =>
    decodeGoogleEnvelope(
      envelope({ testNotification: {}, subscriptionNotification: {} }),
    )
  );
});
Deno.test("push HTTP codes reflect authentication and durable processing", async () => {
  const { billing } = harness();
  const request = () =>
    new Request("https://local.test", {
      method: "POST",
      body: JSON.stringify(envelope({ testNotification: {} })),
    });
  is(
    (await googlePushHandler(request(), () => billing, async () => 401)).status,
    401,
  );
  is(
    (await googlePushHandler(request(), () => billing, async () => 200)).status,
    200,
  );
  const failing = harness({ databaseFail: true }).billing;
  const real = new Request("https://local.test", {
    method: "POST",
    body: JSON.stringify(
      envelope({
        subscriptionNotification: {
          notificationType: 2,
          purchaseToken: "mock-token",
        },
      }),
    ),
  });
  is(
    (await googlePushHandler(real, () => failing, async () => 200)).status,
    503,
  );
});
Deno.test("verification HTTP rejects invalid identity and ignores forged entitlements", async () => {
  let args: unknown[] = [];
  const request = () =>
    new Request("https://local.test", {
      method: "POST",
      headers: { Authorization: "Bearer mock-session" },
      body: JSON.stringify({
        source: "google_play",
        productId: "super_likes_5",
        serverVerificationData: "mock-token",
        tier: "platinum",
        quantity: 999999,
        price: 0,
      }),
    });
  const deps = {
    authenticate: async () => "verified-user",
    google: async (...values: unknown[]) => {
      args = values;
      return { verified: true };
    },
    apple: async () => ({}),
  };
  is(
    (await storeVerificationHandler(request(), {
      ...deps,
      authenticate: async () => null,
    })).status,
    401,
  );
  is((await storeVerificationHandler(request(), deps)).status, 200);
  equal(args, ["mock-token", "one_time", "super_likes_5", "verified-user"]);
});
