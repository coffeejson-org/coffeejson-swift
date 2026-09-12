#!/usr/bin/env node
// The registry's display label for every gear id, generated into the package that
// has to render one.
//
// A document naming registered gear carries no display string: the id is the wire
// form and the label is the edge, so a consumer that cannot resolve the id has
// nothing to show but the slug. This package is a reference consumer, so it ships
// the registry's own neutral labels. A consumer with localized strings passes its
// own map to `Gear.displayLabel(using:)`.
//
// Aliases resolve to the same label as their canonical id, which is what an alias is.
//
// Usage: node scripts/gen-gear-labels.mjs [path to a coffeejson checkout]
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");

export function renderGearLabels(gear) {
  const rows = [];
  for (const e of gear) {
    rows.push([e.id, e.label]);
    for (const a of e.aliases ?? []) rows.push([a, e.label]);
  }
  rows.sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));

  const body = rows
    .map(([k, v]) => `            ${JSON.stringify(k)}: ${JSON.stringify(v)},`)
    .join("\n");
  const out = `// GENERATED from the gear registry by scripts/gen-gear-labels.mjs — do not edit by hand.
//
// A document naming registered gear carries no display string of its own, so a
// consumer supplies one. Aliases resolve to the label of the id they name.

/// The gear registry's neutral display labels, for rendering a known \`Gear/id\`.
public enum GearLabels {
    /// Every id and alias the registry carries, keyed by language tag. \`en\` is the
    /// only tag it can supply today, because it states one label per entry.
    public static let byLanguage: [String: [String: String]] = [
        "en": [
${body}
        ],
    ]

    /// The labels for a language tag. \`ja-JP\` narrows to \`ja\` before falling back
    /// to \`en\`. The tag is the *consumer's* locale, never a document's \`lang\`: the
    /// same gear reads the same way whatever language the document was written in.
    public static func forLanguage(_ tag: String? = nil) -> [String: String] {
        if let tag {
            if let exact = byLanguage[tag] { return exact }
            if let base = byLanguage[String(tag.prefix { $0 != "-" })] { return base }
        }
        return byLanguage["en"] ?? [:]
    }
}
`;
  return { out, count: rows.length };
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
