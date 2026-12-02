import {
  googleEventType,
  GoogleSnapshot,
  parseGoogleOneTime,
  parseGoogleSubscription,
} from "./google_play_model.ts";

export interface GoogleBillingDependencies {
  request(path: string, init?: RequestInit): Promise<Response>;
  rpc(
    name: string,
    params: Record<string, unknown>,
  ): Promise<{ data: any; error: unknown }>;
  allowTestPurchases: boolean;
  authorizeTestUser?: (userId: string) => Promise<boolean>;
  testEmail?: (userId: string) => string | undefined;
  allowCommercialPurchases?: boolean;
  observePurchase?: (
    snapshot: GoogleSnapshot,
    tokenHash: string,
  ) => Promise<void>;
  now?: () => Date;
}

export class GoogleBilling {
  constructor(private readonly deps: GoogleBillingDependencies) {}
  private path = "/androidpublisher/v3/applications/ca.maplov.app";

  private async rpc(name: string, params: Record<string, unknown>) {
    const result = await this.deps.rpc(name, params);
    // Never propagate a provider/DB exception that could embed a raw receipt.
    if (result.error) {
      const failure = result.error as { code?: string; message?: string };
      if (
        failure.code === "42501" &&
        [
          "GOOGLE_TEST_ACCOUNT_NOT_ALLOWED",
          "GOOGLE_COMMERCIAL_PURCHASES_DISABLED",
        ].includes(failure.message ?? "")
      ) {
        throw new Error(failure.message);
      }
      throw new Error("GOOGLE_BILLING_DATABASE_FAILED");
    }
    return result.data;
  }

  async verify(
    token: string,
    kind: "subscription" | "one_time",
    productId?: string,
  ): Promise<GoogleSnapshot> {
    if (!token || token.length > 4096) throw new Error("INVALID_GOOGLE_TOKEN");
    const verifiedAt = (this.deps.now?.() ?? new Date()).toISOString();
    const resource = kind === "subscription" ? "subscriptionsv2" : "productsv2";
    const response = await this.deps.request(
      `${this.path}/purchases/${resource}/tokens/${encodeURIComponent(token)}`,
    );
    if (!response.ok) throw new Error("GOOGLE_BILLING_LOOKUP_FAILED");
    const body = await response.json();
    const snapshot = kind === "subscription"
      ? parseGoogleSubscription(body, token, productId, verifiedAt)
      : parseGoogleOneTime(body, token, productId, verifiedAt);
    // Reading a sandbox receipt must remain possible after test access is
    // revoked: refunds/revocations still need the authoritative provider state.
    return snapshot;
  }

  async apply(snapshot: GoogleSnapshot, userId?: string) {
    let testAuthorized = false;
    let testEmail: string | undefined;
    if (
      snapshot.environment === "sandbox" && this.deps.allowTestPurchases &&
      this.deps.authorizeTestUser
    ) {
      const subject = await this.rpc("google_play_purchase_subject", {
        snapshot_value: snapshot,
        claim_user: userId ?? null,
      });
      if (subject?.user_id) {
        testAuthorized = await this.deps.authorizeTestUser(subject.user_id);
        if (testAuthorized) testEmail = this.deps.testEmail?.(subject.user_id);
      }
    }
    // This RPC commits the entitlement and finalization job together. Provider
    // acknowledgement/consumption is strictly AFTER this durable boundary.
    const applied = await this.rpc("apply_google_play_purchase", {
      snapshot_value: snapshot,
      claim_user: userId ?? null,
      test_authorized_value: testAuthorized,
      test_email_value: testEmail ?? null,
      commercial_enabled_value: this.deps.allowCommercialPurchases === true,
    });
    let finalized = applied.finalization === "none";
    if (!finalized && !applied.stale) {
      try {
        const action = applied.finalization;
        if (!["consume", "acknowledge"].includes(action)) {
          throw new Error("INVALID_FINALIZATION");
        }
        const type = snapshot.kind === "subscription"
          ? "subscriptions"
          : "products";
        const url = `${this.path}/purchases/${type}/${
          encodeURIComponent(snapshot.productId)
        }/tokens/${encodeURIComponent(snapshot.token)}:${action}`;
        const response = await this.deps.request(url, {
          method: "POST",
          body: action === "acknowledge" ? "{}" : undefined,
        });
        if (!response.ok) {
          // Covers a lost successful consume/ack response: confirm with a new
          // authoritative read instead of treating a 409/400 as success.
          const refreshed = await this.verify(
            snapshot.token,
            snapshot.kind,
            snapshot.productId,
          );
          finalized = refreshed.needsFinalization === "none";
        } else finalized = true;
      } catch (_) {
        finalized = false;
      }
      await this.rpc("google_play_finalization_result", {
        token_hash_value: applied.tokenHash,
        completed: finalized,
      });
    }
    // Optional history enrichment is strictly after the existing durable grant
    // and finalization. It cannot change whether the purchase succeeded.
    if (this.deps.observePurchase) {
      try {
        await this.deps.observePurchase(snapshot, applied.tokenHash);
      } catch (_) { /* no payment side effect */ }
    }
    return {
      verified: true,
      durable: true,
      entitled: applied.entitled === true,
      status: applied.status,
      subscriptionId: applied.subscriptionId,
      purchaseId: applied.purchaseId,
      finalizationPending: !finalized,
      ...(applied.testAuthorizationRequired
        ? { testAuthorizationRequired: true }
        : {}),
    };
  }

  async purchase(
    token: string,
    kind: "subscription" | "one_time",
    productId?: string,
    userId?: string,
  ) {
    return this.apply(await this.verify(token, kind, productId), userId);
  }

  async notification(
    messageId: string,
    notification: Record<string, any>,
  ): Promise<{ received: true; review?: boolean }> {
    await this.rpc("google_play_inbox_record", {
      message_id_value: messageId,
      notification_value: notification,
    });
    try {
      const sub = notification.subscriptionNotification;
      const one = notification.oneTimeProductNotification;
      const voided = notification.voidedPurchaseNotification;
      let review = false;
      if (notification.testNotification) {
        // A transport test never creates a purchase or grants membership.
      } else if (
        sub && googleEventType(Number(sub.notificationType)) !== null
      ) {
        await this.purchase(String(sub.purchaseToken ?? ""), "subscription");
      } else if (one && [1, 2].includes(Number(one.notificationType))) {
        await this.purchase(
          String(one.purchaseToken ?? ""),
          "one_time",
          String(one.sku ?? ""),
        );
      } else if (voided && [1, 2].includes(Number(voided.productType))) {
        // RTDN is authenticated but still only an invalidation hint. The
        // current provider snapshot determines rights and refundable quantity.
        const kind = Number(voided.productType) === 1
          ? "subscription"
          : "one_time";
        const snapshot = await this.verify(
          String(voided.purchaseToken ?? ""),
          kind,
        );
        await this.apply(snapshot);
      } else {
        // Unknown codes and pending chargeback reviews are retained for review;
        // they are NEVER implicitly classified as plan changes or refunds.
        review = true;
      }
      await this.rpc("google_play_inbox_record", {
        message_id_value: messageId,
        notification_value: notification,
        state_value: review ? "review" : "processed",
      });
      return { received: true, ...(review ? { review: true } : {}) };
    } catch (error) {
      const policyDenied = error instanceof Error &&
        [
          "GOOGLE_TEST_ACCOUNT_NOT_ALLOWED",
          "GOOGLE_COMMERCIAL_PURCHASES_DISABLED",
        ].includes(error.message);
      await this.rpc("google_play_inbox_record", {
        message_id_value: messageId,
        notification_value: notification,
        state_value: policyDenied ? "review" : "pending",
        error_code_value: policyDenied
          ? "PURCHASE_AUTHORIZATION_REQUIRED"
          : "RECONCILIATION_REQUIRED",
      });
      if (policyDenied) return { received: true, review: true };
      throw new Error("GOOGLE_NOTIFICATION_RETRY_REQUIRED");
    }
  }

  async reconcile(deadlineMs = Infinity) {
    const work = await this.rpc("google_play_retry_work", { limit_value: 25 });
    let completed = 0;
    let failed = 0;
    for (const entry of work.notifications ?? []) {
      if (Date.now() >= deadlineMs) break;
      try {
        await this.notification(entry.message_id, entry.notification);
        completed++;
      } catch (_) {
        failed++;
      }
    }
    for (const entry of work.purchases ?? []) {
      if (Date.now() >= deadlineMs) break;
      try {
        const result = await this.purchase(
          entry.purchase_token,
          entry.kind,
          entry.product_id,
        );
        await this.rpc("google_play_reconciliation_result", {
          token_value: entry.purchase_token,
          success: true,
        });
        if (result.finalizationPending) failed++;
        else completed++;
      } catch (_) {
        await this.rpc("google_play_reconciliation_result", {
          token_value: entry.purchase_token,
          success: false,
        });
        failed++;
      }
    }
    return { completed, failed };
  }
}
