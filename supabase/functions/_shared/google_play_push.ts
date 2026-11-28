import {
  createRemoteJWKSet,
  jwtVerify,
  type JWTVerifyGetKey,
} from "npm:jose@6.1.0";
import type { GoogleBilling } from "./google_play_processing.ts";

export const googlePushConfiguration = {
  email: "maplov-rtdn-push@maplov.iam.gserviceaccount.com",
  audience:
    "https://heqkgexzlhdnmrkuikle.supabase.co/functions/v1/google-play-rtdn",
  subscription: "projects/maplov/subscriptions/maplov-billing-rtdn-push",
  packageName: "ca.maplov.app",
};
const googleKeys = createRemoteJWKSet(
  new URL("https://www.googleapis.com/oauth2/v3/certs"),
);

// Preserve the deployed endpoint's verified JWT restrictions. Tests inject a
// local key resolver and never contact Google or use a production JWT.
export async function verifyGooglePush(
  request: Request,
  key: JWTVerifyGetKey = googleKeys,
  audience = googlePushConfiguration.audience,
  email = googlePushConfiguration.email,
) {
  const authorization = request.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return 401;
  try {
    const { payload } = await jwtVerify(authorization.slice(7), key, {
      issuer: ["https://accounts.google.com", "accounts.google.com"],
      audience,
      algorithms: ["RS256"],
      requiredClaims: ["exp", "iat", "email"],
    });
    return payload.email === email && payload.email_verified === true
      ? 200
      : 403;
  } catch (_) {
    return 401;
  }
}

export function decodeGoogleEnvelope(envelope: Record<string, any>) {
  if (
    envelope.subscription !== googlePushConfiguration.subscription ||
    typeof envelope.message?.data !== "string" ||
    typeof envelope.message?.messageId !== "string" ||
    envelope.message.messageId.length < 1 ||
    envelope.message.messageId.length > 200 ||
    envelope.message.data.length > 100_000
  ) throw new Error("INVALID_GOOGLE_ENVELOPE");
  const notification = JSON.parse(
    new TextDecoder().decode(
      Uint8Array.from(atob(envelope.message.data), (c) => c.charCodeAt(0)),
    ),
  );
  if (notification.packageName !== googlePushConfiguration.packageName) {
    throw new Error("INVALID_GOOGLE_PACKAGE");
  }
  const types = [
    "testNotification",
    "subscriptionNotification",
    "oneTimeProductNotification",
    "voidedPurchaseNotification",
    "pendingRefundReviewNotification",
  ];
  if (types.filter((type) => notification[type] != null).length !== 1) {
    throw new Error("INVALID_GOOGLE_NOTIFICATION");
  }
  return { messageId: envelope.message.messageId, notification };
}

export async function googlePushHandler(
  request: Request,
  billing: () => GoogleBilling,
  authenticate: (request: Request) => Promise<number> = verifyGooglePush,
): Promise<Response> {
  if (request.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }
  const authStatus = await authenticate(request);
  if (authStatus !== 200) {
    return new Response("Unauthorized", { status: authStatus });
  }
  let decoded;
  try {
    decoded = decodeGoogleEnvelope(await request.json());
  } catch (_) {
    return new Response("Invalid Google notification", { status: 400 });
  }
  try {
    const result = await billing().notification(
      decoded.messageId,
      decoded.notification,
    );
    return Response.json(result);
  } catch (_) {
    // No exception objects, JWTs or purchase tokens in logs or responses.
    return new Response("Billing reconciliation will be retried", {
      status: 503,
    });
  }
}
