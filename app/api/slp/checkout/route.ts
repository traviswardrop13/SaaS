import { freeTherapistAccess } from "@/lib/therapistAccess";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export function POST() {
  return freeTherapistAccess();
}
