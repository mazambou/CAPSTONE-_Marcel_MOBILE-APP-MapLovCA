export interface MaintenanceDependencies {
  secret: string | undefined;
  enabled: boolean;
  google(): Promise<unknown>;
  refunds(): Promise<unknown>;
  platinum(): Promise<unknown>;
  record(
    task: string,
    run?: string,
    result?: Record<string, unknown>,
    failed?: boolean,
  ): Promise<string>;
}

export async function billingMaintenanceHandler(
  request: Request,
  deps: MaintenanceDependencies,
) {
  if (request.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }
  if (
    !deps.secret ||
    request.headers.get("Authorization") !== `Bearer ${deps.secret}`
  ) {
    return new Response("Unauthorized", { status: 401 });
  }
  if (!deps.enabled) return Response.json({ enabled: false }, { status: 409 });
  let task: string;
  try {
    const body = await request.json();
    task = body.task ?? "all";
    if (!["all", "google", "refunds", "platinum"].includes(task)) {
      throw new Error();
    }
  } catch (_) {
    return new Response("Invalid task", { status: 400 });
  }
  let run: string | undefined;
  const result: Record<string, unknown> = {};
  let failed = false;
  try {
    run = await deps.record(task);
    // Isolate failures: refunds do not prevent already verified monthly rights
    // from being processed. Never serialize raw errors into the job history.
    for (const name of ["google", "refunds", "platinum"] as const) {
      if (task !== "all" && task !== name) continue;
      try {
        result[name] = await deps[name]();
        const counters = result[name] as Record<string, unknown> | null;
        if (
          counters && typeof counters.failed === "number" && counters.failed > 0
        ) failed = true;
      } catch (_) {
        result[name] = { failed: true };
        failed = true;
      }
    }
    await deps.record(task, run, result, failed);
    return Response.json({ runId: run, result }, {
      status: failed ? 503 : 200,
    });
  } catch (_) {
    return new Response("Maintenance will be retried", { status: 503 });
  }
}
