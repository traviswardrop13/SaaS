import catalog from "@/lib/studioRuntime/studio-catalog.json";

// These are the same additional R words as the iPhone's local writer.
// Keep the stock catalog intact for guided projects and six-step originals.
const rotation = {
  ...catalog.words,
  R: [...catalog.words.R,
    { word: "ribbon", emoji: "🎀" },
    { word: "raccoon", emoji: "🦝" },
    { word: "river", emoji: "🏞️" },
  ],
};

// Resolve the public word selector locally. Only these canonical word and
// picture pairs are used in prompts, compiles, and saved activity validation.
export function originalCatalog(input: unknown, wordPack?: unknown): typeof catalog | null {
  if (wordPack === undefined) return catalog;
  if (typeof wordPack !== "string" || wordPack.length > 64 ||
      !input || typeof input !== "object" || !("length" in input) || input.length !== 4 ||
      !("sound" in input) || typeof input.sound !== "string" ||
      !Object.prototype.hasOwnProperty.call(rotation, input.sound)) return null;
  const names = wordPack.split("-");
  if (names.length !== 4 || new Set(names).size !== 4) return null;
  const bank = rotation[input.sound as keyof typeof rotation];
  const selected = [];
  for (const name of names) {
    const pair = bank.find(w => w.word === name);
    if (!pair) return null;
    selected.push(pair);
  }
  return { ...catalog, words: { ...catalog.words, [input.sound]: selected } };
}
