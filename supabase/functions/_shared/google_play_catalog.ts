export type GoogleTier = "plus" | "vip" | "platinum";
export const googleSubscriptionTiers: Readonly<Record<string, GoogleTier>> = {
  maplov_plus_monthly: "plus",
  maplov_elite_monthly: "vip",
  maplov_vip_monthly: "vip",
  maplov_premium_plus: "plus",
  maplov_premium_vip: "vip",
  maplov_platinum: "platinum",
};
export const googleLegacyIds = new Set([
  "maplov_plus_monthly",
  "maplov_elite_monthly",
  "maplov_vip_monthly",
]);
export const googleOneTimeProducts: Readonly<
  Record<string, {
    optionId: string;
    kind: "boost" | "country_pass" | "international_pass" | "super_likes";
    durationSeconds?: number;
    credits?: number;
  }>
> = {
  boost_30min: {
    optionId: "boost-30min",
    kind: "boost",
    durationSeconds: 1800,
  },
  boost_3h: { optionId: "boost-3h", kind: "boost", durationSeconds: 10800 },
  boost_24h: { optionId: "boost-24h", kind: "boost", durationSeconds: 86400 },
  country_pass_24h: {
    optionId: "country-pass-24h",
    kind: "country_pass",
    durationSeconds: 86400,
  },
  country_pass_7d: {
    optionId: "country-pass-7d",
    kind: "country_pass",
    durationSeconds: 604800,
  },
  international_pass_24h: {
    optionId: "international-pass-24h",
    kind: "international_pass",
    durationSeconds: 86400,
  },
  international_pass_7d: {
    optionId: "international-pass-7d",
    kind: "international_pass",
    durationSeconds: 604800,
  },
  super_likes_5: { optionId: "super-likes-5", kind: "super_likes", credits: 5 },
  super_likes_15: {
    optionId: "super-likes-15",
    kind: "super_likes",
    credits: 15,
  },
  super_likes_30: {
    optionId: "super-likes-30",
    kind: "super_likes",
    credits: 30,
  },
};

export function googleBasePlan(productId: string, basePlanId: unknown) {
  const tier = googleSubscriptionTiers[productId];
  if (!tier) throw new Error("UNKNOWN_GOOGLE_PRODUCT");
  if (googleLegacyIds.has(productId)) {
    return { tier, prepaid: false, basePlanId: String(basePlanId ?? "") };
  }
  const periods = [
    "monthly",
    "quarterly",
    "semiannual",
    "yearly",
    "prepaid-1m",
    "prepaid-3m",
    "prepaid-6m",
    "prepaid-12m",
  ];
  if (
    typeof basePlanId !== "string" ||
    !periods.some((period) => basePlanId === `${tier}-${period}`)
  ) {
    throw new Error("UNKNOWN_GOOGLE_BASE_PLAN");
  }
  return { tier, prepaid: basePlanId.includes("-prepaid-"), basePlanId };
}
