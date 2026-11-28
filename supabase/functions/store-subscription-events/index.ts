import { googlePushHandler, verifyGooglePush, googlePushConfiguration } from '../_shared/google_play_push.ts';
import { googleBilling } from '../_shared/google_play_runtime.ts';
import {
  adminClient,
  appleEventFromTransaction,
  applyVerifiedStoreEvent,
  decodeAppleNotification,
  StoreEventType,
} from '../_shared/store_billing.ts';

function json(body: Record<string, unknown>, status = 200): Response {
  return Response.json(body, { status });
}

function appleEventType(type: string, subtype?: string): StoreEventType {
  switch (type) {
    case 'SUBSCRIBED':
      return 'purchase';
    case 'DID_RENEW':
      return 'renewal';
    case 'DID_RECOVER':
      return 'recovery';
    case 'DID_FAIL_TO_RENEW':
    case 'GRACE_PERIOD_EXPIRED':
      return 'billing_issue';
    case 'EXPIRED':
      return 'expiration';
    case 'REFUND':
    case 'REVOKE':
      return 'refund';
    case 'DID_CHANGE_RENEWAL_STATUS':
      return subtype === 'AUTO_RENEW_DISABLED' ? 'cancellation' : 'recovery';
    default:
      return 'plan_change';
  }
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ error: 'Method not allowed' }, 405);
  try {
    const originalRequest = request.clone();
    const body = await request.json();
    const admin = adminClient();

    if (typeof body.signedPayload === 'string') {
      const { runtime, notification } = await decodeAppleNotification(body.signedPayload);
      if (notification.notificationType === 'TEST') return json({ received: true });
      const signedTransaction = notification.data?.signedTransactionInfo;
      if (!signedTransaction) throw new Error('Apple notification has no transaction');
      const transaction = await runtime.verifier.verifyAndDecodeTransaction(
        signedTransaction,
      ) as Record<string, any>;
      let autoRenewEnabled = true;
      if (notification.data?.signedRenewalInfo) {
        const renewal = await runtime.verifier.verifyAndDecodeRenewalInfo(
          notification.data.signedRenewalInfo,
        ) as Record<string, any>;
        autoRenewEnabled = renewal.autoRenewStatus === 1 ||
          renewal.autoRenewStatus === 'AUTO_RENEW_ENABLED';
      }
      const eventType = appleEventType(
        String(notification.notificationType),
        notification.subtype ? String(notification.subtype) : undefined,
      );
      const event = appleEventFromTransaction(
        transaction,
        runtime.environment,
        eventType,
        String(notification.notificationUUID ?? `apple:${transaction.transactionId}:${eventType}`),
        autoRenewEnabled,
      );
      await applyVerifiedStoreEvent(admin, event);
      return json({ received: true });
    }

    if (body.message?.data) {
      // Retain the old route without duplicating its business logic. An
      // explicitly configured old audience remains valid on this route only.
      return googlePushHandler(originalRequest, googleBilling, (req) => verifyGooglePush(req, undefined,
        Deno.env.get('GOOGLE_PUBSUB_AUDIENCE') ?? googlePushConfiguration.audience,
        Deno.env.get('GOOGLE_PUBSUB_SERVICE_ACCOUNT') ?? googlePushConfiguration.email));
    }

    return json({ error: 'Unsupported store notification' }, 400);
  } catch (error) {
    // A non-2xx response asks the store transport to retry transient failures.
    return json({ error: 'Store notification could not be reconciled' }, 503);
  }
});
