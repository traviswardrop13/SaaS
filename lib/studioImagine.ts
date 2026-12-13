// Server-only. Render the same fixed vocabulary as the local editor.
// No conversation, drawings, user-authored script or provider enters this path.
import { randomUUID } from "node:crypto";
import { readActivity, type StudioActivity } from "@/lib/studio";
import catalog from "@/public/studio-catalog.json";

type Choices = { kind: "game" | "book"; sound: string };
type Preview = { ok: false } | {
  ok: true;
  project: Choices & { length: 4; manuscript: unknown };
};
type Compiler = {
  compile(brief: Choices & { length: 4; idea: string }, manuscript: unknown,
    words: typeof catalog, id: string): StudioActivity | null;
};

const compiler: Compiler = require("@/public/studio-original.js");
const imagine: {
  configure(words: typeof catalog, compiler: Compiler, runtime: unknown): void;
  valid(input: unknown): input is Choices;
  render(input: Choices, prior: null): Preview;
} = require("@/public/imagine.js");
imagine.configure(catalog, compiler, require("@/public/studio-script.js"));

export function imagineEnabled(): boolean {
  return process.env.SONA_STUDIO_ENABLED === "1" && process.env.SONA_STUDIO_IMAGINE === "1";
}

// Called only after the current clinician, recipient and creation grant
// have been checked. The shared validator checks all eleven fields, three
// distinct subjects and exactly four gestures before any scene is built.
export function buildImagine(input: unknown): StudioActivity | null {
  if (!imagineEnabled() || !imagine.valid(input)) return null;
  const result = imagine.render(input, null);
  if (!result.ok) return null;
  const { kind, sound, length, manuscript } = result.project;
  if (kind !== input.kind || sound !== input.sound || length !== 4) return null;
  // Never share the fixed preview ID from the local renderer. Recompile
  // under the server's catalog and apply the same checks as a shelf read.
  return readActivity(compiler.compile(
    { kind, sound, length, idea: "Create an original adventure." }, manuscript, catalog, randomUUID(),
  ));
}
