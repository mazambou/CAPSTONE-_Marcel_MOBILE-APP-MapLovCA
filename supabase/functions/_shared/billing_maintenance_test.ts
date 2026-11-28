import { strict as assert } from "node:assert";
import {
  billingMaintenanceHandler,
  type MaintenanceDependencies,
} from "./billing_maintenance.ts";
import { GoogleVoidedReconciler } from "./google_play_voided.ts";
import {
  GoogleBilling,
  type GoogleBillingDependencies,
} from "./google_play_processing.ts";

function jobs(overrides: Partial<MaintenanceDependencies> = {}) {
  const calls: string[] = [];
  const deps: MaintenanceDependencies = {
    secret: "mock-job-secret",
    enabled: true,
    google: async () => {
      calls.push("google");
      return { completed: 1 };
    },
    refunds: async () => {
      calls.push("refunds");
      return { completed: 1 };
    },
    platinum: async () => {
      calls.push("platinum");
      return { granted: 1 };
    },
    record: async (_, run) => {
      calls.push(run ? "finish" : "start");
      return "mock-run";
    },
    ...overrides,
  };
  const request = (
    body: unknown = { task: "all" },
    auth = "Bearer mock-job-secret",
  ) =>
    new Request("http://local.test", {
      method: "POST",
      headers: { Authorization: auth },
      body: JSON.stringify(body),
    });
  return { calls, deps, request };
}
Deno.test("maintenance is disabled without the explicit server switch", async () => {
  const h = jobs({ enabled: false });
  assert.equal(
    (await billingMaintenanceHandler(h.request(), h.deps)).status,
    409,
  );
  assert.deepEqual(h.calls, []);
});
Deno.test("maintenance rejects browser users, missing secrets, methods and tasks", async () => {
  const h = jobs();
  assert.equal(
    (await billingMaintenanceHandler(
      h.request({}, "Bearer user-session"),
      h.deps,
    )).status,
    401,
  );
  assert.equal(
    (await billingMaintenanceHandler(h.request(), {
      ...h.deps,
      secret: undefined,
    })).status,
    401,
  );
  assert.equal(
    (await billingMaintenanceHandler(new Request("http://local.test"), h.deps))
      .status,
    405,
  );
  assert.equal(
    (await billingMaintenanceHandler(h.request({ task: "deploy" }), h.deps))
      .status,
    400,
  );
  assert.deepEqual(h.calls, []);
});
Deno.test("maintenance reuses retries, refunds and allocation with durable counters", async () => {
  const h = jobs();
  assert.equal(
    (await billingMaintenanceHandler(h.request(), h.deps)).status,
    200,
  );
  assert.deepEqual(h.calls, [
    "start",
    "google",
    "refunds",
    "platinum",
    "finish",
  ]);
});
Deno.test("one failing maintenance component does not leak exceptions or stop independent work", async () => {
  const h = jobs({
    google: async () => {
      throw new Error("mock-sensitive-provider-error");
    },
  });
  const response = await billingMaintenanceHandler(h.request(), h.deps);
  assert.equal(response.status, 503);
  assert.ok(!JSON.stringify(await response.json()).includes("sensitive"));
  assert.deepEqual(h.calls, ["start", "refunds", "platinum", "finish"]);
});
Deno.test("single task selection does not run other tasks", async () => {
  const h = jobs();
  await billingMaintenanceHandler(h.request({ task: "platinum" }), h.deps);
  assert.deepEqual(h.calls, ["start", "platinum", "finish"]);
});
Deno.test("durable retry counters still mark the job as failed when provider work failed", async () => {
  const h = jobs({ google: async () => ({ completed: 2, failed: 1 }) });
  assert.equal(
    (await billingMaintenanceHandler(h.request(), h.deps)).status,
    503,
  );
});

function voidedHarness(
  options: {
    failPage?: number;
    badToken?: boolean;
    busy?: boolean;
    failLookup?: boolean;
    unknown?: boolean;
  } = {},
) {
  let page = 0;
  let saved: string | null = null;
  let leaseBusy = options.busy;
  const rows = new Map<string, any>();
  const paths: string[] = [];
  const actions: string[] = [];
  const rpcCalls: { name: string; params: Record<string, unknown> }[] = [];
  const deps: GoogleBillingDependencies = {
    allowTestPurchases: false,
    request: async (path) => {
      paths.push(path);
      if (path.includes("voidedpurchases?")) {
        page++;
        if (page === options.failPage || options.badToken && saved) {
          return new Response(null, { status: options.badToken ? 400 : 503 });
        }
        const body = {
          voidedPurchases: [{
            purchaseToken: `mock-${page}`,
            orderId: `order-${page}`,
            voidedTimeMillis: "1700000000000",
            voidedQuantity: 1,
          }],
          tokenPagination: page % 2 === 1
            ? { nextPageToken: `page-${page + 1}` }
            : {},
        };
        return Response.json(body);
      }
      if (options.failLookup) return new Response(null, { status: 503 });
      return Response.json({
        purchaseStateContext: { purchaseState: "PURCHASED" },
        purchaseCompletionTime: "2026-11-01T00:00:00Z",
        orderId: "mock-order",
        obfuscatedExternalAccountId: "mock-account",
        productLineItem: [{
          productId: "super_likes_5",
          productOfferDetails: {
            purchaseOptionId: "super-likes-5",
            quantity: 3,
            refundableQuantity: 1,
            consumptionState: "CONSUMPTION_STATE_CONSUMED",
          },
        }],
      });
    },
    rpc: async (name, params) => {
      rpcCalls.push({ name, params });
      let data: unknown = null;
      if (name === "google_voided_scan_claim") {
        data = leaseBusy ? { busy: true } : {
          lease: "mock-lease",
          start: "2026-11-01T00:00:00Z",
          end: "2026-11-27T00:00:00Z",
          pageToken: saved,
        };
      }
      if (name === "google_voided_scan_page") {
        for (const event of params.events_value as any[]) {
          rows.set(event.orderId, {
            id: event.orderId,
            purchase_token: event.purchaseToken,
            product_id: "super_likes_5",
            kind: options.unknown ? null : "one_time",
          });
        }
        saved = params.next_token_value as string | null;
      }
      if (name === "google_voided_work") data = [...rows.values()];
      if (name === "apply_google_play_purchase") {
        const snapshot = params.snapshot_value as any;
        assert.equal(snapshot.refundedQuantity, 2); // Current API value, not list quantity=1.
        actions.push("durable-apply");
        data = {
          entitled: true,
          status: "active",
          tokenHash: "mock-hash",
          finalization: "none",
        };
      }
      if (name === "google_voided_result" && params.success) {
        rows.delete(params.event_id_value as string);
      }
      return { data, error: null };
    },
  };
  return {
    reconciler: new GoogleVoidedReconciler(deps, new GoogleBilling(deps)),
    paths,
    actions,
    rpcCalls,
    busy: () => {
      leaseBusy = true;
    },
  };
}
Deno.test("voided list requests both product types, partial quantities and bounded pages", async () => {
  const h = voidedHarness();
  const result = await h.reconciler.reconcile();
  assert.equal(result.pages, 2);
  assert.equal(result.completed, 2);
  const first = new URL(`https://local.test${h.paths[0]}`);
  assert.equal(first.searchParams.get("type"), "1");
  assert.equal(
    first.searchParams.get("includeQuantityBasedPartialRefund"),
    "true",
  );
  assert.ok(h.paths.some((path) => path.includes("token=page-2")));
  assert.equal(h.actions.length, 2);
});
Deno.test("pagination resumes the stored token on the next invocation", async () => {
  const h = voidedHarness();
  await h.reconciler.reconcile(1);
  await h.reconciler.reconcile(1);
  assert.ok(
    h.paths.filter((path) => path.includes("voidedpurchases?"))[1].includes(
      "token=page-2",
    ),
  );
});
Deno.test("failed page does not advance its cursor or discard durable work", async () => {
  const h = voidedHarness({ failPage: 2 });
  const result = await h.reconciler.reconcile();
  assert.equal(result.pages, 1);
  assert.equal(result.failed, 1);
  assert.equal(result.completed, 1);
  assert.equal(
    h.rpcCalls.filter((call) => call.name === "google_voided_scan_page").length,
    1,
  );
});
Deno.test("expired pagination token resets the page while durable event IDs remain", async () => {
  const h = voidedHarness({ badToken: true });
  await h.reconciler.reconcile(1);
  await h.reconciler.reconcile(1);
  assert.equal(
    h.rpcCalls.filter((call) => call.name === "google_voided_scan_release").at(
      -1,
    )?.params.reset_page,
    true,
  );
});
Deno.test("lease prevents parallel list scans and provider failures never grant rights", async () => {
  const h = voidedHarness({ failLookup: true });
  const result = await h.reconciler.reconcile(1);
  assert.equal(result.failed, 1);
  assert.equal(h.actions.length, 0);
  h.busy();
  const next = await h.reconciler.reconcile();
  assert.equal(next.busy, true);
  assert.equal(
    h.paths.filter((path) => path.includes("voidedpurchases?")).length,
    1,
  );
});
Deno.test("unknown receipts are identified by the provider without trusting list quantities", async () => {
  const h = voidedHarness({ unknown: true });
  const result = await h.reconciler.reconcile(1);
  assert.equal(result.completed, 1);
  assert.equal(h.actions.length, 1);
});
Deno.test("a spent time budget leaves queued refunds durable for the next invocation", async () => {
  const h = voidedHarness();
  const result = await h.reconciler.reconcile(2, 0);
  assert.equal(result.pages, 0);
  assert.equal(result.completed, 0);
  assert.equal(h.paths.length, 0);
  assert.ok(
    h.rpcCalls.some((call) => call.name === "google_voided_scan_release"),
  );
});
Deno.test("provider reconciliation errors are recorded without receipt-bearing exception messages", async () => {
  const calls: { name: string; params: Record<string, unknown> }[] = [];
  const billing = new GoogleBilling({
    allowTestPurchases: false,
    request: async () => {
      throw new Error("mock-receipt-secret");
    },
    rpc: async (name, params) => {
      calls.push({ name, params });
      return {
        data: name === "google_play_retry_work"
          ? {
            purchases: [{
              purchase_token: "mock-known-token",
              kind: "subscription",
              product_id: "maplov_platinum",
            }],
          }
          : null,
        error: null,
      };
    },
  });
  const result = await billing.reconcile();
  assert.equal(result.failed, 1);
  const recorded = calls.find((call) =>
    call.name === "google_play_reconciliation_result"
  );
  assert.equal(recorded?.params.success, false);
  assert.ok(!JSON.stringify(recorded).includes("mock-receipt-secret"));
});
