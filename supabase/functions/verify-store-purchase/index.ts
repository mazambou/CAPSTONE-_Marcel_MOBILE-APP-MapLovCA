import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { adminClient, applyVerifiedStoreEvent, verifyAppleSubscription } from '../_shared/store_billing.ts';
import { googleBilling } from '../_shared/google_play_runtime.ts';
import { storeVerificationHandler } from '../_shared/store_verification_http.ts';

Deno.serve((request) => storeVerificationHandler(request, {
  authenticate: async (authorization) => {
    const userClient = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!,
      { global: { headers: { Authorization: authorization } }, auth: { persistSession: false,autoRefreshToken: false } });
    const { data: { user },error } = await userClient.auth.getUser();
    return error ? null : user?.id ?? null;
  },
  google: (token,kind,productId,userId) => googleBilling().purchase(token,kind,productId,userId),
  apple: async (transactionId,productId,restored,userId) => {
    const event = await verifyAppleSubscription(transactionId,productId,restored ? 'restore' : 'purchase');
    const subscriptionId = await applyVerifiedStoreEvent(adminClient(),event,userId);
    return { verified: true,durable: true,entitled: ['active','cancelled'].includes(event.status) &&
      !!event.periodEnd && Date.parse(event.periodEnd)>Date.now(),finalizationPending: false,
      subscriptionId,tier: event.tier,status: event.status,periodEnd: event.periodEnd };
  },
}));
