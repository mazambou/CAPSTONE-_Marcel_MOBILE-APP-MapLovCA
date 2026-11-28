import { billingRuntime } from "../_shared/google_play_runtime.ts";
import { GoogleVoidedReconciler } from "../_shared/google_play_voided.ts";
import { billingMaintenanceHandler } from "../_shared/billing_maintenance.ts";

Deno.serve((request) => {
  // No credentials or network work before the shared handler authenticates.
  // Runtime setup is lazy: unauthenticated/disabled jobs do not access data.
  let runtime: ReturnType<typeof billingRuntime> | undefined;
  const services = () => runtime ??= billingRuntime();
  const rpc = (name: string, params: Record<string, unknown>) =>
    services().rpc(name, params);
  return billingMaintenanceHandler(request, {
    secret: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
    enabled: Deno.env.get("BILLING_MAINTENANCE_ENABLED") === "true",
    google: () => services().billing.reconcile(Date.now() + 35000),
    refunds: () =>
      new GoogleVoidedReconciler(services().dependencies, services().billing)
        .reconcile(
          2,
          Date.now() + 35000,
        ),
    platinum: async () => {
      const members = await rpc("google_play_sandbox_members", {});
      if (members.error) throw new Error("TEST_ACCESS_LOOKUP_FAILED");
      for (const member of members.data ?? []) {
        const allowed = services().dependencies.allowTestPurchases &&
          await services().authorizeTestUser(member.user_id);
        const recorded = await rpc("record_google_play_test_access", {
          user_id_value: member.user_id,
          allowed_value: allowed,
          email_value: allowed
            ? services().dependencies.testEmail(member.user_id)
            : null,
        });
        if (recorded.error) throw new Error("TEST_ACCESS_REFRESH_FAILED");
      }
      const result = await rpc("allocate_platinum_monthly_benefits", {
        limit_value: 100,
      });
      if (result.error) throw new Error("PLATINUM_ALLOCATION_FAILED");
      return result.data;
    },
    record: async (task, run, result, failed) => {
      const recorded = await rpc("billing_job_record", {
        task_value: task,
        run_value: run ?? null,
        result_value: result ?? {},
        failed: failed ?? false,
      });
      if (recorded.error) throw new Error("BILLING_JOB_RECORD_FAILED");
      return recorded.data;
    },
  });
});
