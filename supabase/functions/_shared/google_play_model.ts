import {
  googleBasePlan,
  googleLegacyIds,
  googleOneTimeProducts,
} from "./google_play_catalog.ts";

export type GoogleSnapshot = {
  kind: "subscription" | "one_time";
  token: string;
  productId: string;
  basePlanId?: string;
  purchaseOptionId?: string;
  tier?: string;
  status:
    | "active"
    | "cancelled"
    | "expired"
    | "pending"
    | "past_due"
    | "refunded";
  periodStart?: string;
  periodEnd?: string;
  linkedToken?: string;
  obfuscatedAccountId?: string;
  orderId?: string;
  quantity: number;
  refundedQuantity: number;
  autoRenewEnabled: boolean;
  environment: "sandbox" | "production";
  verifiedAt: string;
  needsFinalization: "acknowledge" | "consume" | "none";
};

export function googleStatus(
  state: string,
  expiresAt?: string,
  now = Date.now(),
): GoogleSnapshot["status"] {
  if (
    state === "SUBSCRIPTION_STATE_PENDING" ||
    state === "SUBSCRIPTION_STATE_UNSPECIFIED"
  ) return "pending";
  if (state === "SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED") {
    return "expired";
  }
  if (
    state === "SUBSCRIPTION_STATE_ON_HOLD" ||
    state === "SUBSCRIPTION_STATE_PAUSED"
  ) return "past_due";
  if (state === "SUBSCRIPTION_STATE_EXPIRED") return "expired";
  if (
    ![
      "SUBSCRIPTION_STATE_ACTIVE",
      "SUBSCRIPTION_STATE_IN_GRACE_PERIOD",
      "SUBSCRIPTION_STATE_CANCELED",
    ].includes(state)
  ) {
    throw new Error("UNKNOWN_GOOGLE_SUBSCRIPTION_STATE");
  }
  if (!expiresAt || !Number.isFinite(Date.parse(expiresAt))) {
    throw new Error("MISSING_GOOGLE_EXPIRY");
  }
  if (Date.parse(expiresAt) <= now) return "expired";
  return state === "SUBSCRIPTION_STATE_CANCELED" ? "cancelled" : "active";
}

function timestamp(value: unknown): string | undefined {
  if (value == null) return undefined;
  if (typeof value !== "string" || !Number.isFinite(Date.parse(value))) {
    throw new Error("INVALID_GOOGLE_TIMESTAMP");
  }
  return new Date(value).toISOString();
}

export function parseGoogleSubscription(
  body: Record<string, any>,
  token: string,
  requestedProductId?: string,
  verifiedAt = new Date().toISOString(),
): GoogleSnapshot {
  // MapLov sells single-tier subscriptions, not bundles. Fail closed on a new
  // multi-line response rather than assigning an arbitrary tier.
  if (!Array.isArray(body.lineItems) || body.lineItems.length !== 1) {
    throw new Error("UNSUPPORTED_GOOGLE_LINE_ITEMS");
  }
  const line = body.lineItems[0];
  if (
    typeof line.productId !== "string" ||
    (requestedProductId && line.productId !== requestedProductId)
  ) throw new Error("GOOGLE_PRODUCT_MISMATCH");
  const plan = googleBasePlan(line.productId, line.offerDetails?.basePlanId);
  if (
    !googleLegacyIds.has(line.productId) &&
    plan.prepaid !== (line.prepaidPlan != null)
  ) throw new Error("GOOGLE_PLAN_TYPE_MISMATCH");
  const periodEnd = timestamp(line.expiryTime);
  const status = googleStatus(body.subscriptionState, periodEnd);
  return {
    kind: "subscription",
    token,
    productId: line.productId,
    basePlanId: plan.basePlanId,
    tier: plan.tier,
    status,
    periodStart: timestamp(body.startTime),
    periodEnd,
    linkedToken: body.linkedPurchaseToken,
    obfuscatedAccountId: body.externalAccountIdentifiers
      ?.obfuscatedExternalAccountId,
    orderId: line.latestSuccessfulOrderId ?? body.latestOrderId,
    quantity: 1,
    refundedQuantity: 0,
    autoRenewEnabled: !plan.prepaid &&
      line.autoRenewingPlan?.autoRenewEnabled === true,
    environment: body.testPurchase != null ? "sandbox" : "production",
    verifiedAt,
    needsFinalization:
      body.acknowledgementState === "ACKNOWLEDGEMENT_STATE_PENDING" &&
        ["active", "cancelled"].includes(status)
        ? "acknowledge"
        : "none",
  };
}

export function parseGoogleOneTime(
  body: Record<string, any>,
  token: string,
  requestedProductId?: string,
  verifiedAt = new Date().toISOString(),
): GoogleSnapshot {
  if (
    !Array.isArray(body.productLineItem) || body.productLineItem.length !== 1
  ) throw new Error("UNSUPPORTED_GOOGLE_LINE_ITEMS");
  const line = body.productLineItem[0];
  const product = googleOneTimeProducts[line.productId];
  if (
    !product || (requestedProductId && line.productId !== requestedProductId)
  ) throw new Error("GOOGLE_PRODUCT_MISMATCH");
  const details = line.productOfferDetails;
  if (details?.purchaseOptionId !== product.optionId) {
    throw new Error("GOOGLE_PURCHASE_OPTION_MISMATCH");
  }
  const quantity = details.quantity;
  const refundable = details.refundableQuantity;
  if (
    !Number.isSafeInteger(quantity) || quantity < 1 || quantity > 1000 ||
    !Number.isSafeInteger(refundable) || refundable < 0 || refundable > quantity
  ) throw new Error("INVALID_GOOGLE_QUANTITY");
  const state = body.purchaseStateContext?.purchaseState;
  if (!["PURCHASED", "PENDING", "CANCELLED"].includes(state)) {
    throw new Error("UNKNOWN_GOOGLE_PURCHASE_STATE");
  }
  const completed = timestamp(body.purchaseCompletionTime);
  if (state === "PURCHASED" && (!completed || !body.orderId)) {
    throw new Error("INCOMPLETE_GOOGLE_PURCHASE");
  }
  return {
    kind: "one_time",
    token,
    productId: line.productId,
    purchaseOptionId: details.purchaseOptionId,
    status: state === "PENDING"
      ? "pending"
      : state === "CANCELLED" || refundable === 0
      ? "refunded"
      : "active",
    periodStart: completed,
    orderId: body.orderId,
    quantity,
    refundedQuantity: state === "CANCELLED" ? quantity : quantity - refundable,
    obfuscatedAccountId: body.obfuscatedExternalAccountId,
    autoRenewEnabled: false,
    environment: body.testPurchaseContext != null ? "sandbox" : "production",
    verifiedAt,
    needsFinalization: state === "PURCHASED" && refundable > 0 &&
        details.consumptionState === "CONSUMPTION_STATE_YET_TO_BE_CONSUMED"
      ? "consume"
      : "none",
  };
}

export function googleEventType(code: number): string | null {
  const types: Record<number, string> = {
    1: "recovery",
    2: "renewal",
    3: "cancellation",
    4: "purchase",
    5: "billing_issue",
    6: "billing_issue",
    7: "recovery",
    8: "reconcile",
    9: "reconcile",
    10: "billing_issue",
    11: "reconcile",
    12: "refund",
    13: "expiration",
    17: "plan_change",
    18: "cancellation",
    19: "reconcile",
    20: "pending_cancelled",
    21: "reconcile",
    22: "reconcile",
  };
  return types[code] ?? null;
}
