#!/usr/bin/env node
// The registry's display label for every gear id, generated into the package that
// has to render one.
//
// The id is the wire form and the label is what a person reads, so a consumer that
// cannot resolve the id shows the document's own label, or the slug. This package is
// a reference consumer, so it ships the registry's own neutral labels, and beside
// them each name a maker publishes in its own language (the registry's `names`). A
// consumer with localized strings passes its own map to `Gear.displayLabel(using:)`.
//
// Aliases resolve to the same label and names as their canonical id.
//
// Usage: node scripts/gen-gear-labels.mjs [path to a coffeejson checkout]
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");

export function renderGearLabels(gear) {
  const tables = { en: [] };
  for (const e of gear) {
    const keys = [e.id, ...(e.aliases ?? [])];
    for (const k of keys) tables.en.push([k, e.label]);
    for (const [lang, { name }] of Object.entries(e.names ?? {})) {
      tables[lang] ??= [];
      for (const k of keys) tables[lang].push([k, name]);
    }
  }
  const byKey = (a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0);
  const langs = Object.keys(tables).sort((a, b) =>
    a === "en" ? -1 : b === "en" ? 1 : a < b ? -1 : a > b ? 1 : 0,
  );
  const body = langs
    .map((lang) => {
      const rows = tables[lang]
        .sort(byKey)
        .map(([k, v]) => `            ${JSON.stringify(k)}: ${JSON.stringify(v)},`)
        .join("\n");
      return `        ${JSON.stringify(lang)}: [\n${rows}\n        ],`;
    })
    .join("\n");
  const count = tables.en.length;
  const out = `// GENERATED from the gear registry by scripts/gen-gear-labels.mjs — do not edit by hand.
//
// A document naming registered gear need carry no display string of its own, so a
// consumer supplies one. Aliases resolve to the label and names of the id they name.

/// The gear registry's display names, for rendering a known \`Gear/id\`.
public enum GearLabels {
    /// Names keyed by language tag. \`en\` holds the registry's neutral label for
    /// every id and alias. Every other tag holds only the names a maker publishes in
    /// that language, so it is read through \`\`forLanguage(_:)\`\`, which falls back to
    /// \`en\` for each id it lacks.
    public static let byLanguage: [String: [String: String]] = [
${body}
    ]

    /// The names for a language tag: the registry's label for every id, with the
    /// maker's own name in that language over it where the registry has one.
    /// \`ja-JP\` narrows to \`ja\`, and no tag gives the labels alone. The tag is the
    /// *consumer's* locale, never a document's \`lang\`: the same gear reads the same
    /// way whatever language the document was written in.
    public static func forLanguage(_ tag: String? = nil) -> [String: String] {
        let labels = byLanguage["en"] ?? [:]
        guard let tag else { return labels }
        let names = byLanguage[tag] ?? byLanguage[String(tag.prefix { $0 != "-" })] ?? [:]
        return labels.merging(names) { _, name in name }
    }
}
`;
  return { out, count };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const spec = process.argv[2] ?? join(root, "..", "coffeejson");
  const { gear } = JSON.parse(
    readFileSync(join(spec, "registries/gear.json"), "utf8"),
  );
  const { out, count } = renderGearLabels(gear);
  writeFileSync(join(root, "Sources/CoffeeJSON/GearLabels.swift"), out);
  console.log(
    `wrote Sources/CoffeeJSON/GearLabels.swift — ${count} ids and aliases`,
  );
}
