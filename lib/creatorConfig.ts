// USD in cents. Shared by the ledger, both dashboards and the script quota.
export const creatorPay = {
  bonusCents: 1000,
  bonusHours: 48,
  rateCents: 300,
  viewsPerUnit: 1000,
  capCents: 10000,
  goalCents: 500,
  days: 30,
  taxCents: 60000,
  maxLinks: 4,
  scriptsPerDay: 20,
} as const;
