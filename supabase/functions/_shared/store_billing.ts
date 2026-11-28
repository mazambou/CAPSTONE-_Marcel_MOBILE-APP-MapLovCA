import {
  createClient,
  SupabaseClient,
} from "https://esm.sh/@supabase/supabase-js@2";
import { Buffer } from "node:buffer";
import { googleSubscriptionTiers } from "./google_play_catalog.ts";
import { parseGoogleSubscription } from "./google_play_model.ts";
import {
  AppStoreServerAPIClient,
  Environment,
  SignedDataVerifier,
} from "npm:@apple/app-store-server-library@3.1.0";

export type StoreProvider = "apple" | "google";
export type StoreEventType =
  | "purchase"
  | "restore"
  | "renewal"
  | "cancellation"
  | "expiration"
  | "refund"
  | "billing_issue"
  | "recovery"
  | "plan_change";

export type VerifiedStoreEvent = {
  provider: StoreProvider;
  providerEventId: string;
  eventType: StoreEventType;
  externalSubscriptionId: string;
  providerTransactionId: string;
  originalTransactionId?: string;
  productId: string;
  tier: "plus" | "vip" | "platinum";
  status:
    | "pending"
    | "active"
    | "past_due"
    | "cancelled"
    | "expired"
    | "refunded";
  periodStart?: string;
  periodEnd?: string;
  autoRenewEnabled: boolean;
  amountMinor?: number;
  currencyCode?: string;
  environment?: string;
  metadata: Record<string, unknown>;
};

export function tierForProduct(productId: string): "plus" | "vip" | "platinum" {
  const tier = googleSubscriptionTiers[productId];
  if (!tier) {
    throw new Error(`Unknown MapLov subscription product: ${productId}`);
  }
  return tier;
}

export function adminClient(): SupabaseClient {
  return createClient(
    requiredEnv("SUPABASE_URL"),
    requiredEnv("SUPABASE_SERVICE_ROLE_KEY"),
    { auth: { persistSession: false, autoRefreshToken: false } },
  );
}

export async function applyVerifiedStoreEvent(
  admin: SupabaseClient,
  event: VerifiedStoreEvent,
  userId?: string,
): Promise<string> {
  const { data, error } = await admin.rpc("apply_store_subscription_event", {
    user_id_value: userId ?? null,
    provider_value: event.provider,
    provider_event_id_value: event.providerEventId,
    event_type_value: event.eventType,
    external_subscription_id_value: event.externalSubscriptionId,
    provider_transaction_id_value: event.providerTransactionId,
    original_transaction_id_value: event.originalTransactionId ?? null,
    product_id_value: event.productId,
    tier_value: event.tier,
    status_value: event.status,
    period_start_value: event.periodStart ?? null,
    period_end_value: event.periodEnd ?? null,
    auto_renew_enabled_value: event.autoRenewEnabled,
    amount_minor_value: event.amountMinor ?? null,
    currency_code_value: event.currencyCode ?? null,
    environment_value: event.environment ?? null,
    metadata_value: event.metadata,
  });
  if (error) throw new Error(error.message);
  return data as string;
}

function requiredEnv(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`${name} is not configured`);
  return value;
}

function toBase64Url(value: Uint8Array | string): string {
  const bytes = typeof value === "string"
    ? new TextEncoder().encode(value)
    : value;
  return Buffer.from(bytes).toString("base64url");
}

function pemToBytes(pem: string): Uint8Array {
  const encoded = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\\n/g, "")
    .replace(/\s/g, "");
  return Uint8Array.from(Buffer.from(encoded, "base64"));
}

let googleAccessToken: { value: string; expiresAt: number } | undefined;

export async function getGoogleAccessToken(
  forceRefresh = false,
): Promise<string> {
  if (
    !forceRefresh && googleAccessToken &&
    googleAccessToken.expiresAt > Date.now() + 60_000
  ) {
    return googleAccessToken.value;
  }
  const credentials = JSON.parse(
    requiredEnv("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"),
  );
  if (
    credentials.client_email !==
      "maplov-billing@maplov.iam.gserviceaccount.com" ||
    typeof credentials.private_key !== "string"
  ) throw new Error("GOOGLE_BILLING_CREDENTIALS_INVALID");
  const now = Math.floor(Date.now() / 1000);
  const header = toBase64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = toBase64Url(JSON.stringify({
    iss: credentials.client_email,
    scope: "https://www.googleapis.com/auth/androidpublisher",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const unsigned = `${header}.${claims}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    new Uint8Array(pemToBytes(credentials.private_key)).buffer,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const assertion = `${unsigned}.${toBase64Url(new Uint8Array(signature))}`;
  const response = await fetch("https://oauth2.googleapis.com/token", {
    signal: AbortSignal.timeout(15_000),
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!response.ok) throw new Error(`Google OAuth failed (${response.status})`);
  const body = await response.json();
  if (
    typeof body.access_token !== "string" ||
    !Number.isFinite(Number(body.expires_in))
  ) throw new Error("GOOGLE_OAUTH_RESPONSE_INVALID");
  googleAccessToken = {
    value: body.access_token,
    expiresAt: Date.now() + Number(body.expires_in ?? 3600) * 1000,
  };
  return googleAccessToken.value;
}

export async function googlePublisherRequest(
  path: string,
  init?: RequestInit,
): Promise<Response> {
  if (!path.startsWith("/androidpublisher/v3/applications/")) {
    throw new Error("INVALID_GOOGLE_API_PATH");
  }
  const token = await getGoogleAccessToken();
  const response = await fetch(
    `https://androidpublisher.googleapis.com${path}`,
    {
      ...init,
      signal: AbortSignal.timeout(15_000),
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
    },
  );
  if (response.status === 401) googleAccessToken = undefined;
  return response;
}

export async function verifyGoogleSubscription(
  purchaseToken: string,
  requestedProductId?: string,
  eventType: StoreEventType = "purchase",
  providerEventId?: string,
): Promise<VerifiedStoreEvent> {
  const packageName = Deno.env.get("GOOGLE_PLAY_PACKAGE_NAME") ??
    "ca.maplov.app";
  if (packageName !== "ca.maplov.app") {
    throw new Error("INVALID_GOOGLE_PACKAGE_CONFIGURATION");
  }
  const verifiedAt = new Date().toISOString();
  const path =
    `/androidpublisher/v3/applications/${encodeURIComponent(packageName)}` +
    `/purchases/subscriptionsv2/tokens/${encodeURIComponent(purchaseToken)}`;
  const response = await googlePublisherRequest(path);
  if (!response.ok) {
    throw new Error(`Google Play rejected the purchase (${response.status})`);
  }
  const purchase = await response.json();
  const snapshot = parseGoogleSubscription(
    purchase,
    purchaseToken,
    requestedProductId,
    verifiedAt,
  );
  const tokenHash = Array.from(
    new Uint8Array(
      await crypto.subtle.digest(
        "SHA-256",
        new TextEncoder().encode(purchaseToken),
      ),
    ),
  )
    .map((value) => value.toString(16).padStart(2, "0")).join("");
  const transactionId = snapshot.orderId ?? `pending:${tokenHash}`;
  return {
    provider: "google",
    providerEventId: providerEventId ?? `client:${eventType}:${transactionId}`,
    eventType,
    externalSubscriptionId: `gplay:${tokenHash}`,
    providerTransactionId: transactionId,
    productId: snapshot.productId,
    tier: tierForProduct(snapshot.productId),
    status: snapshot.status,
    periodStart: snapshot.periodStart,
    periodEnd: snapshot.periodEnd,
    autoRenewEnabled: snapshot.autoRenewEnabled,
    environment: snapshot.environment,
    metadata: {
      packageName,
      google_token_hash: tokenHash,
      base_plan_id: snapshot.basePlanId,
      subscriptionState: purchase.subscriptionState,
      acknowledgementState: purchase.acknowledgementState,
    },
  };
}

type AppleRuntime = {
  client: AppStoreServerAPIClient;
  verifier: SignedDataVerifier;
  environment: string;
};

function appleRuntime(environment: "production" | "sandbox"): AppleRuntime {
  const bundleId = Deno.env.get("APPLE_BUNDLE_ID") ?? "ca.maplov.app";
  const rootCertificates = JSON.parse(
    requiredEnv("APPLE_ROOT_CERTIFICATES_BASE64"),
  )
    .map((value: string) => Buffer.from(value, "base64"));
  const production = environment === "production";
  const appAppleIdText = Deno.env.get("APPLE_APP_ID");
  const appAppleId = production && appAppleIdText
    ? Number(appAppleIdText)
    : undefined;
  const selectedEnvironment = production
    ? Environment.PRODUCTION
    : Environment.SANDBOX;
  return {
    client: new AppStoreServerAPIClient(
      requiredEnv("APPLE_IAP_PRIVATE_KEY").replace(/\\n/g, "\n"),
      requiredEnv("APPLE_IAP_KEY_ID"),
      requiredEnv("APPLE_IAP_ISSUER_ID"),
      bundleId,
      selectedEnvironment,
    ),
    verifier: new SignedDataVerifier(
      rootCertificates,
      true,
      selectedEnvironment,
      bundleId,
      appAppleId,
    ),
    environment,
  };
}

export async function decodeAppleNotification(signedPayload: string): Promise<{
  runtime: AppleRuntime;
  notification: Record<string, any>;
}> {
  for (const environment of ["production", "sandbox"] as const) {
    try {
      const runtime = appleRuntime(environment);
      const notification = await runtime.verifier.verifyAndDecodeNotification(
        signedPayload,
      );
      return { runtime, notification: notification as Record<string, any> };
    } catch (_) { /* Try the other verified Apple environment. */ }
  }
  throw new Error("Apple notification signature is invalid");
}

function appleDate(value: unknown): string | undefined {
  if (typeof value !== "number" && typeof value !== "string") return undefined;
  const numeric = Number(value);
  const date = Number.isFinite(numeric)
    ? new Date(numeric)
    : new Date(String(value));
  return Number.isNaN(date.getTime()) ? undefined : date.toISOString();
}

export function appleEventFromTransaction(
  transaction: Record<string, any>,
  environment: string,
  eventType: StoreEventType,
  providerEventId: string,
  autoRenewEnabled = true,
): VerifiedStoreEvent {
  if (
    !transaction.transactionId || !transaction.originalTransactionId ||
    !transaction.productId
  ) {
    throw new Error("Apple returned incomplete transaction data");
  }
  const periodEnd = appleDate(transaction.expiresDate);
  if (!periodEnd) throw new Error("Apple returned no subscription expiry");
  const revoked = transaction.revocationDate != null;
  const status: VerifiedStoreEvent["status"] = revoked
    ? "refunded"
    : periodEnd && Date.parse(periodEnd) <= Date.now()
    ? "expired"
    : eventType === "cancellation"
    ? "cancelled"
    : "active";
  return {
    provider: "apple",
    providerEventId,
    eventType: revoked ? "refund" : eventType,
    externalSubscriptionId: transaction.originalTransactionId,
    providerTransactionId: transaction.transactionId,
    originalTransactionId: transaction.originalTransactionId,
    productId: transaction.productId,
    tier: tierForProduct(transaction.productId),
    status,
    periodStart: appleDate(transaction.purchaseDate),
    periodEnd,
    autoRenewEnabled: revoked ? false : autoRenewEnabled,
    amountMinor: typeof transaction.price === "number"
      ? Math.round(transaction.price / 10)
      : undefined,
    currencyCode: transaction.currency,
    environment,
    metadata: {
      bundleId: transaction.bundleId,
      appAccountToken: transaction.appAccountToken,
      transactionReason: transaction.transactionReason,
      revocationReason: transaction.revocationReason,
    },
  };
}

export async function verifyAppleSubscription(
  transactionId: string,
  requestedProductId: string,
  eventType: StoreEventType = "purchase",
): Promise<VerifiedStoreEvent> {
  for (const environment of ["production", "sandbox"] as const) {
    try {
      const runtime = appleRuntime(environment);
      const response = await runtime.client.getTransactionInfo(transactionId);
      if (typeof response.signedTransactionInfo !== "string") {
        throw new Error("Apple returned no signed transaction");
      }
      const transaction = await runtime.verifier.verifyAndDecodeTransaction(
        response.signedTransactionInfo,
      ) as Record<string, any>;
      if (transaction.productId !== requestedProductId) {
        throw new Error("Apple product does not match the requested product");
      }
      return appleEventFromTransaction(
        transaction,
        environment,
        eventType,
        `client:${eventType}:${transaction.transactionId}`,
      );
    } catch (_) { /* Try the other verified Apple environment. */ }
  }
  throw new Error("Apple rejected the transaction");
}
