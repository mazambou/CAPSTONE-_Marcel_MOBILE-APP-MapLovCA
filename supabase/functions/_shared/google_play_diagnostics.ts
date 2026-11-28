import { googleOneTimeProducts } from "./google_play_catalog.ts";

export interface GoogleDiagnosticDependencies {
  authenticate(request: Request): Promise<"admin" | "user" | "anonymous">;
  credentialsValid(): boolean;
  oauth(): Promise<void>;
  request(path: string, init?: RequestInit): Promise<Response>;
}
export function validGoogleDiagnosticConfiguration(
  raw: string | undefined,
  packageName: string | undefined,
) {
  try {
    const value = JSON.parse(raw ?? "");
    return packageName === "ca.maplov.app" && value.project_id === "maplov" &&
      value.client_email === "maplov-billing@maplov.iam.gserviceaccount.com" &&
      typeof value.private_key === "string" &&
      value.private_key.includes("-----BEGIN PRIVATE KEY-----");
  } catch (_) {
    return false;
  }
}

export async function googleDiagnosticHandler(
  request: Request,
  deps: GoogleDiagnosticDependencies,
) {
  const headers = {
    "Cache-Control": "no-store",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers":
      "authorization,apikey,content-type,x-client-info",
    "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
  };
  if (request.method === "OPTIONS") return new Response("ok", { headers });
  if (!["GET", "POST"].includes(request.method)) {
    return new Response("Method not allowed", { status: 405, headers });
  }
  let role;
  try {
    role = await deps.authenticate(request);
  } catch (_) {
    role = "anonymous";
  }
  if (role !== "admin") {
    return Response.json({ error: "Administrator required" }, {
      status: role === "anonymous" ? 401 : 403,
      headers,
    });
  }
  const result = {
    configurationValid: false,
    oauthObtained: false,
    catalogReadable: false,
    catalogComplete: false,
    subscriptions: [] as Record<string, unknown>[],
    products: [] as Record<string, unknown>[],
    counts: { subscriptions: 0, basePlans: 0, oneTimeProducts: 0 },
    permissionScope:
      "Catalog reads only; purchase/refund permissions are not proven by this diagnostic.",
  };
  try {
    result.configurationValid = deps.credentialsValid();
    if (!result.configurationValid) {
      return Response.json(
        { ...result, error: "GOOGLE_CONFIGURATION_INVALID" },
        { headers },
      );
    }
    await deps.oauth();
    result.oauthObtained = true;
    const path = "/androidpublisher/v3/applications/ca.maplov.app";
    for (
      const [tier, id] of [["plus", "maplov_premium_plus"], [
        "vip",
        "maplov_premium_vip",
      ], ["platinum", "maplov_platinum"]]
    ) {
      const response = await deps.request(`${path}/subscriptions/${id}`, {
        method: "GET",
      });
      if (!response.ok) {
        result.subscriptions.push({
          productId: id,
          httpStatus: response.status,
        });
        continue;
      }
      const body = await response.json();
      if (body.productId !== id || !Array.isArray(body.basePlans)) {
        result.subscriptions.push({
          productId: id,
          httpStatus: 200,
          valid: false,
        });
        continue;
      }
      const plans = [
        "monthly",
        "quarterly",
        "semiannual",
        "yearly",
        "prepaid-1m",
        "prepaid-3m",
        "prepaid-6m",
        "prepaid-12m",
      ]
        .map((period) => `${tier}-${period}`);
      const present = plans.filter((plan) =>
        body.basePlans.some((item: Record<string, unknown>) =>
          item.basePlanId === plan
        )
      );
      result.counts.subscriptions++;
      result.counts.basePlans += present.length;
      result.subscriptions.push({
        productId: id,
        httpStatus: 200,
        present: present,
        missing: plans.filter((plan) => !present.includes(plan)),
      });
    }
    for (const [id, product] of Object.entries(googleOneTimeProducts)) {
      const response = await deps.request(`${path}/oneTimeProducts/${id}`, {
        method: "GET",
      });
      if (!response.ok) {
        result.products.push({ productId: id, httpStatus: response.status });
        continue;
      }
      const body = await response.json();
      const options = Array.isArray(body.purchaseOptions)
        ? body.purchaseOptions
        : [];
      const option = options.find((item: Record<string, unknown>) =>
        item.purchaseOptionId === product.optionId
      );
      const present = body.productId === id;
      if (present) result.counts.oneTimeProducts++;
      result.products.push({
        productId: id,
        httpStatus: 200,
        present,
        expectedOptionPresent: !!option,
        singlePurchaseOption: options.length === 1,
        legacyCompatible: option?.buyOption?.legacyCompatible === true,
      });
    }
    result.catalogReadable = result.subscriptions.every((item) =>
      item.httpStatus === 200
    ) && result.products.every((item) => item.httpStatus === 200);
    result.catalogComplete = result.counts.subscriptions === 3 &&
      result.counts.basePlans === 24 && result.counts.oneTimeProducts === 10 &&
      result.products.every((item) => item.expectedOptionPresent === true);
    return Response.json(result, { headers });
  } catch (_) {
    // Provider errors may embed OAuth material or credential details. Omit them.
    return Response.json({
      ...result,
      error: result.oauthObtained
        ? "GOOGLE_CATALOG_CHECK_FAILED"
        : "GOOGLE_OAUTH_FAILED",
    }, { headers });
  }
}
