import { strict as assert } from "node:assert";
import {
  authorizedBillingTestAccount,
  type BillingTestAccount,
} from "./billing_test_authorization.ts";
import {
  GoogleBilling,
  type GoogleBillingDependencies,
} from "./google_play_processing.ts";
import {
  googleDiagnosticHandler,
  validGoogleDiagnosticConfiguration,
} from "./google_play_diagnostics.ts";
import { googleOneTimeProducts } from "./google_play_catalog.ts";

const account = {
  id: "mock-owner",
  email: "Owner@MapLov.test",
  email_confirmed_at: "2026-01-01",
};
function access(
  options: {
    ownerId?: string;
    emails?: string;
    user?: BillingTestAccount | null;
    active?: boolean;
  } = {},
) {
  return authorizedBillingTestAccount("mock-owner", {
    ownerId: options.ownerId,
    allowedEmails: options.emails,
    user: async () => options.user === undefined ? account : options.user,
    active: async () => options.active !== false,
  });
}
Deno.test("test owner UUID requires an active account and a confirmed current email", async () => {
  assert.equal(await access({ ownerId: "mock-owner" }), true);
  assert.equal(await access({ ownerId: "mock-owner", active: false }), false);
  assert.equal(
    await access({
      ownerId: "mock-owner",
      user: { ...account, email_confirmed_at: undefined },
    }),
    false,
  );
  assert.equal(
    await access({ ownerId: "mock-owner", user: { ...account, email: "" } }),
    false,
  );
});
Deno.test("explicit email allowlist is canonicalized and does not require the phone exception", async () => {
  assert.equal(
    await access({ emails: " other@maplov.test, OWNER@MAPLOV.TEST " }),
    true,
  );
  assert.equal(await access({ emails: "other@maplov.test" }), false);
  assert.equal(await access(), false);
});
Deno.test("authorization binds the current confirmed email, never an email supplied by the caller", async () => {
  const emails: string[] = [];
  const allowed = await authorizedBillingTestAccount("mock-owner", {
    allowedEmails: "owner@maplov.test",
    user: async () => account,
    active: async () => true,
    onVerifiedEmail: (email) => emails.push(email),
  });
  assert.equal(allowed, true);
  assert.deepEqual(emails, ["owner@maplov.test"]);
});
Deno.test("deleted, banned, mismatched and inaccessible Auth accounts fail closed", async () => {
  for (
    const user of [null, { ...account, deleted_at: "2026-01-01" }, {
      ...account,
      banned_until: "2999-01-01",
    }, { ...account, id: "other-user" }]
  ) assert.equal(await access({ ownerId: "mock-owner", user }), false);
  assert.equal(
    await authorizedBillingTestAccount("mock-owner", {
      ownerId: "mock-owner",
      user: async () => {
        throw new Error("not available");
      },
      active: async () => true,
    }),
    false,
  );
});

function sandbox(
  options: {
    enabled?: boolean;
    allowed?: boolean;
    existing?: boolean;
    subject?: string;
  } = {},
) {
  const calls: { name: string; params: Record<string, unknown> }[] = [];
  const authorized: string[] = [];
  const deps: GoogleBillingDependencies = {
    allowTestPurchases: options.enabled !== false,
    authorizeTestUser: async (id) => {
      authorized.push(id);
      return options.allowed === true;
    },
    request: async (path, init) => {
      assert.ok(
        !init?.method || init.method === "GET",
        "Rejected/cleanup purchases never acknowledge/consume",
      );
      return Response.json({
        purchaseStateContext: { purchaseState: "PURCHASED" },
        orderId: "mock-order",
        purchaseCompletionTime: "2026-01-01T00:00:00Z",
        testPurchaseContext: {},
        productLineItem: [{
          productId: "super_likes_5",
          productOfferDetails: {
            quantity: 3,
            refundableQuantity: 1,
            purchaseOptionId: "super-likes-5",
            consumptionState: "CONSUMPTION_STATE_CONSUMED",
          },
        }],
      });
    },
    rpc: async (name, params) => {
      calls.push({ name, params });
      if (name === "google_play_purchase_subject") {
        return {
          data: { user_id: options.subject ?? "verified-owner" },
          error: null,
        };
      }
      if (name === "apply_google_play_purchase") {
        if (!params.test_authorized_value && !options.existing) {
          return {
            data: null,
            error: {
              code: "42501",
              message: "GOOGLE_TEST_ACCOUNT_NOT_ALLOWED",
            },
          };
        }
        return {
          data: {
            finalization: "none",
            entitled: params.test_authorized_value === true,
            status: "refunded",
            testAuthorizationRequired: params.test_authorized_value !== true,
          },
          error: null,
        };
      }
      return { data: null, error: null };
    },
  };
  return { billing: new GoogleBilling(deps), calls, authorized };
}
Deno.test("sandbox grants authorize the server-resolved receipt owner rather than a supplied client identity", async () => {
  const h = sandbox({ allowed: true });
  await h.billing.purchase(
    "mock-token",
    "one_time",
    "super_likes_5",
    "client-claim",
  );
  assert.deepEqual(h.authorized, ["verified-owner"]);
  assert.equal(
    h.calls.find((x) => x.name === "apply_google_play_purchase")?.params
      .test_authorized_value,
    true,
  );
});
Deno.test("non-allowed testers and the disabled test switch cannot grant new benefits", async () => {
  for (
    const options of [{ allowed: false }, { allowed: true, enabled: false }]
  ) {
    const h = sandbox(options);
    await assert.rejects(
      () => h.billing.purchase("mock-token", "one_time", "super_likes_5"),
      /GOOGLE_TEST_ACCOUNT_NOT_ALLOWED/,
    );
  }
});
Deno.test("refund reads and cleanup remain available after authorization or test switch removal", async () => {
  const h = sandbox({ allowed: false, enabled: false, existing: true });
  const result = await h.billing.purchase(
    "mock-token",
    "one_time",
    "super_likes_5",
  );
  assert.equal(result.durable, true);
  assert.equal(result.entitled, false);
  assert.equal(result.testAuthorizationRequired, true);
});
Deno.test("RTDN rejected grants go to durable review without a new benefit", async () => {
  const h = sandbox({ allowed: false });
  const result = await h.billing.notification("mock-id", {
    oneTimeProductNotification: {
      notificationType: 1,
      purchaseToken: "mock-token",
      sku: "super_likes_5",
    },
  });
  assert.equal(result.review, true);
  assert.equal(
    h.calls.filter((x) => x.name === "google_play_inbox_record").at(-1)?.params
      .state_value,
    "review",
  );
});
Deno.test("reconciliation applies the same authorization and cleanup rules", async () => {
  const h = sandbox({ allowed: false, existing: true });
  await h.billing.notification("mock-id", {
    voidedPurchaseNotification: { productType: 2, purchaseToken: "mock-token" },
  });
  assert.ok(
    h.calls.some((x) =>
      x.name === "apply_google_play_purchase" &&
      x.params.test_authorized_value === false
    ),
  );
});

function diagnostics(
  options: {
    role?: "admin" | "user" | "anonymous";
    invalid?: boolean;
    oauthFail?: boolean;
    status?: number;
    missingPlan?: boolean;
    missingProduct?: boolean;
  } = {},
) {
  const requests: string[] = [];
  let oauthCalls = 0;
  const deps = {
    authenticate: async () => options.role ?? "admin" as const,
    credentialsValid: () => !options.invalid,
    oauth: async () => {
      oauthCalls++;
      if (options.oauthFail) throw new Error("mock-private-key-sensitive");
    },
    request: async (path: string, init?: RequestInit) => {
      assert.equal(init?.method, "GET");
      requests.push(path);
      if (options.status) {
        return new Response("mock-provider-sensitive", {
          status: options.status,
        });
      }
      const id = path.split("/").at(-1)!;
      if (path.includes("/subscriptions/")) {
        const tier = id === "maplov_premium_plus"
          ? "plus"
          : id === "maplov_premium_vip"
          ? "vip"
          : "platinum";
        const periods = [
          "monthly",
          "quarterly",
          "semiannual",
          "yearly",
          "prepaid-1m",
          "prepaid-3m",
          "prepaid-6m",
          "prepaid-12m",
        ];
        return Response.json({
          productId: id,
          basePlans: periods.filter((_, i) => !options.missingPlan || i !== 0)
            .map((p) => ({ basePlanId: `${tier}-${p}` })),
          secret: "mock-not-returned",
        });
      }
      if (options.missingProduct && id === "boost_30min") {
        return new Response(
          null,
          { status: 404 },
        );
      }
      return Response.json({
        productId: id,
        purchaseOptions: [{
          purchaseOptionId: googleOneTimeProducts[id].optionId,
          buyOption: { legacyCompatible: true },
        }],
        secret: "mock-not-returned",
      });
    },
  };
  return { deps, requests, oauthCalls: () => oauthCalls };
}
Deno.test("diagnostic is reserved to authenticated full administrators before any OAuth/network call", async () => {
  for (const role of ["anonymous", "user"] as const) {
    const h = diagnostics({ role });
    const response = await googleDiagnosticHandler(
      new Request("http://local"),
      h.deps,
    );
    assert.equal(response.status, role === "anonymous" ? 401 : 403);
    assert.equal(h.oauthCalls(), 0);
    assert.equal(h.requests.length, 0);
  }
});
Deno.test("diagnostic proves expected 3 products, 24 plans, 10 extras using GET requests only", async () => {
  const h = diagnostics();
  const response = await googleDiagnosticHandler(
    new Request("http://local"),
    h.deps,
  );
  const body = await response.json();
  assert.deepEqual(body.counts, {
    subscriptions: 3,
    basePlans: 24,
    oneTimeProducts: 10,
  });
  assert.equal(body.catalogComplete, true);
  assert.equal(h.requests.length, 13);
  assert.equal(body.oauthObtained, true);
  assert.equal(response.headers.get("Cache-Control"), "no-store");
  assert.ok(!JSON.stringify(body).includes("mock-not-returned"));
});
Deno.test("diagnostic reports missing plans/products and distinguishes permission failures", async () => {
  const h = diagnostics({ missingPlan: true, missingProduct: true });
  const body =
    await (await googleDiagnosticHandler(new Request("http://local"), h.deps))
      .json();
  assert.equal(body.counts.basePlans, 21);
  assert.equal(body.counts.oneTimeProducts, 9);
  assert.equal(body.catalogComplete, false);
  for (const status of [401, 403]) {
    const failed = diagnostics({ status });
    const payload = await (await googleDiagnosticHandler(
      new Request("http://local"),
      failed.deps,
    )).json();
    assert.equal(payload.catalogReadable, false);
    assert.equal(payload.subscriptions[0].httpStatus, status);
    assert.ok(!JSON.stringify(payload).includes("mock-provider-sensitive"));
  }
});
Deno.test("invalid credentials and OAuth errors never return credential or token contents", async () => {
  for (const options of [{ invalid: true }, { oauthFail: true }]) {
    const h = diagnostics(options);
    const text =
      await (await googleDiagnosticHandler(new Request("http://local"), h.deps))
        .text();
    assert.ok(!text.includes("sensitive"));
    assert.equal(h.requests.length, 0);
  }
  assert.equal(
    validGoogleDiagnosticConfiguration("broken", "ca.maplov.app"),
    false,
  );
  assert.equal(
    validGoogleDiagnosticConfiguration(
      JSON.stringify({
        project_id: "wrong",
        client_email: "wrong",
        private_key: "secret",
      }),
      "ca.maplov.app",
    ),
    false,
  );
});
