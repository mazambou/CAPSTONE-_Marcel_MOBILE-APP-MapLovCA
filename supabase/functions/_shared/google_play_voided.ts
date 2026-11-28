import {
  GoogleBilling,
  type GoogleBillingDependencies,
} from "./google_play_processing.ts";

// A durable page is committed before its cursor advances. Provider snapshots,
// rather than sums of overlapping voided-list quantities, determine revocation.
export class GoogleVoidedReconciler {
  constructor(
    private deps: GoogleBillingDependencies,
    private billing: GoogleBilling,
  ) {}
  private async rpc(name: string, params: Record<string, unknown> = {}) {
    const result = await this.deps.rpc(name, params);
    if (result.error) throw new Error("VOIDED_DATABASE_FAILED");
    return result.data;
  }
  async reconcile(maxPages = 2, deadlineMs = Date.now() + 45000) {
    const scan = await this.rpc("google_voided_scan_claim");
    let pages = 0;
    let scanned = 0;
    let completed = 0;
    let failed = 0;
    if (!scan.busy) {
      let resetPage = false;
      let error: string | null = null;
      try {
        let token = scan.pageToken;
        for (
          let index = 0;
          index < Math.min(5, Math.max(1, maxPages));
          index++
        ) {
          if (Date.now() >= deadlineMs) break;
          const query = new URLSearchParams({
            type: "1",
            includeQuantityBasedPartialRefund: "true",
            maxResults: "25",
            startTime: String(Date.parse(scan.start)),
            endTime: String(Date.parse(scan.end)),
          });
          if (token) query.set("token", token);
          const response = await this.deps.request(
            `/androidpublisher/v3/applications/ca.maplov.app/purchases/voidedpurchases?${query}`,
          );
          if (!response.ok) {
            resetPage = response.status === 400 && !!token;
            throw new Error("VOIDED_PROVIDER_FAILED");
          }
          const body = await response.json();
          const events = body.voidedPurchases ?? [];
          const next = body.tokenPagination?.nextPageToken ?? null;
          if (
            !Array.isArray(events) ||
            (next !== null && typeof next !== "string") ||
            (next && next === token)
          ) {
            throw new Error("INVALID_VOIDED_PAGE");
          }
          await this.rpc("google_voided_scan_page", {
            lease_value: scan.lease,
            events_value: events,
            next_token_value: next,
          });
          pages++;
          scanned += events.length;
          token = next;
          if (!token) break;
        }
      } catch (_) {
        error = "VOIDED_SCAN_FAILED";
        failed++;
      } finally {
        await this.rpc("google_voided_scan_release", {
          lease_value: scan.lease,
          error_value: error,
          reset_page: resetPage,
        });
      }
    }
    const work = await this.rpc("google_voided_work", { limit_value: 25 });
    for (const item of work) {
      if (Date.now() >= deadlineMs) break;
      try {
        let snapshot;
        if (item.kind) {
          snapshot = await this.billing.verify(
            item.purchase_token,
            item.kind,
            item.product_id,
          );
        } else {
          // The list API has no product ID/type. Probe only on an authoritative
          // 404, never mask a transient API failure with a different product type.
          const response = await this.deps.request(
            `/androidpublisher/v3/applications/ca.maplov.app/purchases/productsv2/tokens/${
              encodeURIComponent(item.purchase_token)
            }`,
          );
          if (response.status === 404) {
            snapshot = await this.billing.verify(
              item.purchase_token,
              "subscription",
            );
          } else if (response.ok) {
            // Reuse the existing parser/test-environment gate without granting
            // anything from unvalidated list metadata.
            snapshot = await this.billing.verify(
              item.purchase_token,
              "one_time",
            );
          } else throw new Error("VOIDED_PURCHASE_LOOKUP_FAILED");
        }
        const applied = await this.billing.apply(snapshot);
        // Finalization retry already has its own durable queue.
        if (!applied.durable) throw new Error("VOIDED_NOT_DURABLE");
        await this.rpc("google_voided_result", {
          event_id_value: item.id,
          success: true,
        });
        completed++;
      } catch (error) {
        await this.rpc("google_voided_result", {
          event_id_value: item.id,
          success: false,
          review: error instanceof Error &&
            [
              "GOOGLE_TEST_PURCHASES_DISABLED",
              "GOOGLE_TEST_ACCOUNT_NOT_ALLOWED",
              "GOOGLE_COMMERCIAL_PURCHASES_DISABLED",
            ].includes(error.message),
        });
        failed++;
      }
    }
    return { pages, scanned, completed, failed, busy: scan.busy === true };
  }
}
