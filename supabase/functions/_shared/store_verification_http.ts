import {
  googleOneTimeProducts,
  googleSubscriptionTiers,
} from "./google_play_catalog.ts";

export interface StoreVerificationDependencies {
  authenticate(authorization: string): Promise<string | null>;
  google(
    token: string,
    kind: "subscription" | "one_time",
    productId: string,
    userId: string,
  ): Promise<unknown>;
  apple(
    transactionId: string,
    productId: string,
    restored: boolean,
    userId: string,
  ): Promise<unknown>;
}

export async function storeVerificationHandler(
  request: Request,
  deps: StoreVerificationDependencies,
): Promise<Response> {
  if (request.method !== "POST") {
    return Response.json({ error: "Method not allowed" }, { status: 405 });
  }
  const authorization = request.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return Response.json({ error: "Authentication required" }, { status: 401 });
  }
  let userId;
  try {
    userId = await deps.authenticate(authorization);
  } catch (_) {
    userId = null;
  }
  if (!userId) {
    return Response.json({ error: "Invalid session" }, { status: 401 });
  }
  let payload;
  try {
    payload = await request.json();
  } catch (_) {
    return Response.json({ error: "Invalid request" }, { status: 400 });
  }
  if (!payload || typeof payload.productId !== "string") {
    return Response.json({ error: "Invalid product" }, { status: 400 });
  }
  const productId = payload.productId;
  try {
    if (payload.source === "google_play") {
      const kind = Object.hasOwn(googleOneTimeProducts, productId)
        ? "one_time"
        : Object.hasOwn(googleSubscriptionTiers, productId)
        ? "subscription"
        : null;
      if (
        !kind || typeof payload.serverVerificationData !== "string" ||
        !payload.serverVerificationData ||
        payload.serverVerificationData.length > 4096
      ) {
        return Response.json({ error: "Invalid Google purchase" }, {
          status: 400,
        });
      }
      // Client-provided tier/amount/quantity/basePlan/status are NOT forwarded.
      return Response.json(
        await deps.google(
          payload.serverVerificationData,
          kind,
          productId,
          userId,
        ),
      );
    }
    if (payload.source === "app_store") {
      if (
        typeof payload.purchaseId !== "string" || !payload.purchaseId ||
        payload.purchaseId.length > 200
      ) {
        return Response.json({ error: "Invalid Apple purchase" }, {
          status: 400,
        });
      }
      return Response.json(
        await deps.apple(
          payload.purchaseId,
          productId,
          payload.restored === true,
          userId,
        ),
      );
    }
    return Response.json({ error: "Unsupported store source" }, {
      status: 400,
    });
  } catch (error) {
    if (
      error instanceof Error &&
      [
        "GOOGLE_TEST_ACCOUNT_NOT_ALLOWED",
        "GOOGLE_COMMERCIAL_PURCHASES_DISABLED",
      ].includes(error.message)
    ) {
      return Response.json({
        error: "Google purchase is not authorized for this account.",
      }, { status: 403 });
    }
    return Response.json({
      error: "Store purchase could not be verified. Please retry.",
    }, { status: 422 });
  }
}
