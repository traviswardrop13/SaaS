import { NextResponse } from "next/server";
import { AGE_BANDS, catalogItem, positionFits, soundOk } from "@/lib/sonaCatalog";

// Both play routes authenticate and rate-limit before this point. Only
// a verified dashboard can also open a story or a shelf of books.
export async function launchSessionGame(req: Request, exp: number, access: "games" | "dashboard") {
  function error(message: string, status: number) {
    return NextResponse.json({ ok: false, error: message }, { status });
  }

  const b = await req.json().catch(() => null) as Record<string, unknown> | null;
  if (!b || typeof b !== "object" || Array.isArray(b)) return error("Choose a game.", 400);
  const sound = typeof b.sound === "string" ? b.sound : "";
  if (!soundOk(sound)) return error("Choose a sound.", 400);
  const pos = typeof b.pos === "string" ? b.pos : "";
  if (!positionFits(sound, pos)) return error("That word position doesn't fit " + sound + ".", 400);
  const age = typeof b.age === "string" ? b.age : "";
  if ((AGE_BANDS as readonly string[]).indexOf(age) < 0) return error("Choose the child's age.", 400);
  const item = catalogItem(b.key, sound);
  if (!item || (access === "games" && item.kind !== "game")) return error("That game isn't in Sona.", 400);
  return NextResponse.json({ ok: true, exp, go: item.go, key: item.key });
}
