import {
  GoogleSnapshot,
  parseGoogleOneTime,
  parseGoogleSubscription,
} from "./google_play_model.ts";

type PublisherRequest = (path: string, init?: RequestInit) => Promise<Response>;
export function verifiedGoogleMoney(
  value: unknown,
): Record<string, unknown> | null {
  if (!value || typeof value !== "object") return null;
  const money = value as Record<string, unknown>;
  const units = money.units === undefined ? "0" : money.units;
  const nanos = money.nanos === undefined ? 0 : money.nanos;
  if (
    typeof money.currencyCode !== "string" ||
    !/^[A-Z]{3}$/.test(money.currencyCode) ||
    typeof units !== "string" || !/^\d{1,15}$/.test(units) ||
    !Number.isInteger(nanos) || Number(nanos) < 0 || Number(nanos) >= 1e9
  ) return null;
  return { currencyCode: money.currencyCode, units, nanos };
}

/** Optional display evidence only. Never grants, revokes, consumes or acknowledges. */
export async function googlePurchaseDetails(
  snapshot: GoogleSnapshot,
  request: PublisherRequest,
) {
  const root = "/androidpublisher/v3/applications/ca.maplov.app";
  const result: Record<string, unknown> = {
    product_id: snapshot.productId,
    order_id: snapshot.orderId,
    quantity: snapshot.quantity,
    financial_state: "unavailable",
  };
  if (!snapshot.orderId) return null;
  // Re-read after finalization, retaining provider acknowledgement/consumption
  // evidence separately from the entitlement snapshot and its retry state.
  try {
    const response = await request(
      `${root}/purchases/${
        snapshot.kind === "one_time" ? "productsv2" : "subscriptionsv2"
      }/tokens/${encodeURIComponent(snapshot.token)}`,
      { method: "GET", signal: AbortSignal.timeout(5000) },
    );
    if (response.ok) {
      const body = await response.json();
      const fresh = snapshot.kind === "one_time"
        ? parseGoogleOneTime(body, snapshot.token, snapshot.productId)
        : parseGoogleSubscription(body, snapshot.token, snapshot.productId);
      if (fresh.orderId === snapshot.orderId) {
        if (
          [
            "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED",
            "ACKNOWLEDGEMENT_STATE_PENDING",
          ].includes(body.acknowledgementState)
        ) {
          result.acknowledgement_state = body.acknowledgementState;
        }
        const consumed = body.productLineItem?.[0]?.productOfferDetails
          ?.consumptionState;
        if (
          ["CONSUMPTION_STATE_CONSUMED", "CONSUMPTION_STATE_YET_TO_BE_CONSUMED"]
            .includes(consumed)
        ) result.consumption_state = consumed;
        result.provider_verified_at = new Date().toISOString();
      }
    }
  } catch (_) { /* Display evidence never changes payment success. */ }
  try {
    const response = await request(
      `${root}/orders/${encodeURIComponent(snapshot.orderId)}`,
      { method: "GET", signal: AbortSignal.timeout(5000) },
    );
    result.financial_http_status = response.status;
    if (response.ok) {
      const body = await response.json();
      const line = body.lineItems?.[0];
      const quantityMatches = snapshot.kind !== "one_time" ||
        line?.oneTimePurchaseDetails?.quantity === snapshot.quantity;
      const planMatches = snapshot.kind !== "subscription" ||
        !snapshot.basePlanId ||
        line?.subscriptionDetails?.basePlanId === snapshot.basePlanId;
      const money = verifiedGoogleMoney(body.total);
      if (
        body.orderId === snapshot.orderId &&
        body.purchaseToken === snapshot.token &&
        body.lineItems?.length === 1 &&
        line?.productId === snapshot.productId && quantityMatches &&
        planMatches && money &&
        [
          "PROCESSED",
          "CANCELED",
          "PENDING",
          "PENDING_REFUND",
          "PARTIALLY_REFUNDED",
          "REFUNDED",
        ].includes(body.state)
      ) {
        result.verified_total = money;
        result.financial_state = "verified";
        result.order_state = body.state;
        result.financial_verified_at = new Date().toISOString();
        if (typeof line.productTitle === "string") {
          result.provider_title = line.productTitle.slice(0, 500);
        }
      }
    }
  } catch (_) { /* No price fallback from the app or the product catalogue. */ }
  return result;
}
