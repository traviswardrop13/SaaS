// ADD A FAMILY (SLPCLEAN1, 17 Nov 2026): what /api/slp/family reads from the
// dashboard's "Add a family" panel, kept out of the route file (a Next route
// may export only its handlers) so tests can run it.
//
// The panel sends the parent's email (required) and, only if the clinician
// gave them, initials or a nickname, an age and a practice plan (sounds, daily goal and game interests). Nothing
// else is read: the invite is built from these alone (lib/roster's
// normalizeInvite clamps each), so no child's name, note or anything else
// the page might send rides along.

/** What the pending list shows when the clinician gave no initials. */
export const DEFAULT_LABEL = "New family";

/**
 * The parent's address, the shape the other email boxes accept and no longer
 * than an address can be (RFC 5321). "" when missing, null when it does not
 * look like an address.
 */
export function parentEmailOf(v: unknown): string | null {
  if (v === undefined || v === null) return "";
  const e = String(v).trim();
  if (!e) return "";
  if (e.length > 254 || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(e)) return null;
  return e;
}

/** The invite's fields, from the fields the dashboard offers. */
export function familyInvite(body: Record<string, unknown>) {
  const label = typeof body.label === "string" && body.label.trim() ? body.label : DEFAULT_LABEL;
  return { label, age: body.age, sounds: Array.isArray(body.sounds) ? body.sounds : [], pos: body.pos, games: Array.isArray(body.games) ? body.games : null,
    repsPerDay: body.repsPerDay, interests: body.interests, useFamilySounds: body.useFamilySounds === true, note: "" };
}
