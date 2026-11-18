import { createClient } from 'jsr:@supabase/supabase-js@2.110.7';

type AdminClient = ReturnType<typeof createClient>;

// This exception belongs to one verified account. The phone is only a proof
// of possession; it must never become an exception for every phone owner.
export async function personalTestOwner(
  admin: AdminClient,
  phone: string,
): Promise<{ id: string; email: string } | null> {
  const ownerId = Deno.env.get('MAPLOV_TEST_OWNER_USER_ID');
  const allowedPhone = Deno.env.get('MAPLOV_SHARED_TEST_PHONE');
  if (!ownerId || !allowedPhone || phone !== allowedPhone) return null;

  const { data: { user }, error } = await admin.auth.admin.getUserById(ownerId);
  if (error || !user || user.deleted_at || !user.email_confirmed_at ||
      !user.phone_confirmed_at ||
      `+${String(user.phone ?? '').replace(/\D/g, '')}` !== phone) {
    return null;
  }
  const { data: profile, error: profileError } = await admin.from('profiles')
    .select('status').eq('id', ownerId).maybeSingle();
  if (profileError || profile?.status !== 'active' || !user.email) return null;
  return { id: user.id, email: user.email.toLowerCase() };
}

export function isPersonalTestCopy(
  metadata: Record<string, unknown> | undefined,
  phone: string,
): boolean {
  return (
    metadata?.maplov_shared_test_phone_verified === true &&
    metadata.maplov_shared_test_phone === phone
  ) || (
    metadata?.maplov_test_duplicate === true &&
    metadata.maplov_test_phone_verified === true &&
    metadata.maplov_contact_phone === phone
  );
}

export function isAllowedPersonalTestEmail(
  email: string,
  ownerEmail: string,
): boolean {
  if (email === ownerEmail) return true;
  const allowed = (Deno.env.get('MAPLOV_TEST_ALLOWED_EMAILS') ?? '')
    .split(',')
    .map((value) => value.trim().toLowerCase())
    .filter(Boolean);
  return allowed.includes(email);
}
