// Authentication recovered from the deployed endpoint with read-only approval.
// Business processing is shared with the legacy Google route and the verifier.
import { googlePushHandler } from "../_shared/google_play_push.ts";
import { googleBilling } from "../_shared/google_play_runtime.ts";

Deno.serve((request) => googlePushHandler(request, googleBilling));
