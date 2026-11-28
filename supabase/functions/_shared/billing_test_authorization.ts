// Billing reuses the existing configuration names, not the phone/SMS exception.
// No user_metadata, supplied email or client-side test flag is authoritative.
export interface BillingTestAccount {
  id: string;
  email?: string;
  email_confirmed_at?: string;
  deleted_at?: string;
  banned_until?: string;
}
export async function authorizedBillingTestAccount(userId: string, deps: {
  ownerId?: string;
  allowedEmails?: string;
  user(id: string): Promise<BillingTestAccount | null>;
  active(id: string): Promise<boolean>;
  now?: number;
  onVerifiedEmail?: (email: string) => void;
}): Promise<boolean> {
  try {
    const user = await deps.user(userId);
    if (
      !user || user.id !== userId || user.deleted_at ||
      !user.email_confirmed_at ||
      !user.email?.trim() ||
      Date.parse(user.banned_until ?? "") > (deps.now ?? Date.now())
    ) return false;
    const email = user.email.trim().toLowerCase();
    const emails = (deps.allowedEmails ?? "").split(",").map((item) =>
      item.trim().toLowerCase()
    ).filter(Boolean);
    if (userId !== deps.ownerId && !emails.includes(email)) return false;
    if (!await deps.active(userId)) return false;
    deps.onVerifiedEmail?.(email);
    return true;
  } catch (_) {
    return false;
  }
}
