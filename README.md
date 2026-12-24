# CoffeeJSON

The CoffeeJSON core for Swift: wire DTOs, the codec (encode and decode
semantics, unit canonicalization), the imported-model layer, and the share-link
transport. It has no package dependencies. It uses Foundation plus one system
framework (see Platforms), and it has no app-specific types.

The module name is `CoffeeJSON`.

Spec: the CoffeeJSON v1.4 specification at https://coffeejson.org
(repo: https://github.com/coffeejson-org/coffeejson).

## Platforms

iOS 18 · watchOS 11 · macOS 13. The app-platform floors are high on purpose,
and the reason is maintainer capacity, not API need. Nothing in the code
requires iOS 18. This package tests a small matrix rather than claiming a broad
one. If the floor blocks your adoption, open an issue. Widening it needs no
rewrite.

The toolchain floor is `swift-tools-version: 6.0` — Xcode 16 or later.

Apple platforms only: this package does not build on Linux. The share-link
parser reads a compressed payload as well as a plain one, and the decompression
uses Apple's `Compression` framework. Reading both forms is a permanent
contract, so a build with that path removed is not on offer: a link minted by
another implementation would silently fail to open. If you want this on the
server, open an issue.

## Installation

Add the package with Swift Package Manager. In `Package.swift`, state each
platform you build for, at this package's floor or above, or the build stops:

```swift
platforms: [.iOS(.v18), .watchOS(.v11), .macOS(.v13)],
```

Add the dependency:

```swift
.package(url: "https://github.com/coffeejson-org/coffeejson-swift.git", from: "2.3.0")
```

Then add the product to your target:

```swift
.product(name: "CoffeeJSON", package: "coffeejson-swift")
```

In Xcode, choose **File > Add Package Dependencies**. Then enter the repository
URL.

This package's version is independent of the `coffeejson` wire version a
document declares; neither number moves the other. `Codec.currentVersion` is
what an emit stamps, and `Codec.supportedMajorVersion` is the major this build
reads.
This build writes `1.4` and reads every `1.x` document.

The package vends a second product, `CoffeeJSONSchemaTesting`. It is for test
targets only, and [The package validates what it emits](#the-package-validates-what-it-emits-and-vends-that-gate)
gives its contract.

## A scanned link, end to end

```swift
import CoffeeJSON

let imported = try CoffeeJSON.ShareLink.importDocument(fromScanned: scannedText)
guard let recipe = imported.recipes.first else { return }

print(recipe.title)                   // "Tetsu Kasuya 4:6"
print(recipe.methodSlug ?? "")        // "pour_over"
print(recipe.coffeeGrams)             // 20.0 — canonical grams, whatever the wire stated
print(recipe.waterNominalGrams ?? 0)  // 300.0 — the mass to brew with
print(recipe.ratio ?? 0)              // 15.0 — derived when the document states none
for step in recipe.pourSteps {
    switch step.cumulativeWater {
    case .grams(let g): print(step.atSeconds, g, "g")         // 0.0 60.0 g · 45.0 120.0 g · …
    case .milliliters(let ml): print(step.atSeconds, ml, "mL")
    }
}
```

`pourSteps` holds the timed pours and `readOnlySteps` every other step.
`recipe.steps` gives both in the author's order, each as `.pour` or `.readOnly`.

`ShareLink.importDocument(from:)` takes a `URL` where a scanner hands you text,
and `shareURL(forEncodedDocument:host:)` goes the other way. Every failure is an
`ImportError`, whose `kind` names it in the format's shared vocabulary — the
same twelve tokens every implementation reports (`not_a_url`,
`unsupported_version`, `empty_document`, …), and `nil` for a validation fault,
which names a field instead.

## Change one value and share it

```swift
struct NewDose: RecipeConvertible {
    let grams: Double
    let carriedRecipeJSON: Data?
    var wireRecipe: Recipe { Recipe(coffee: .grams(grams)) }
    var ownedRecipeKeys: Set<Recipe.WireKey> { [.coffee] }
}
struct Unchanged: BeanConvertible {
    let carriedBeanJSON: Data?
    var wireBean: Bean { Bean() }
    var ownedBeanKeys: Set<Bean.WireKey> { [] }
}

let imported = try CoffeeJSON.ShareLink.importDocument(fromScanned: scannedText)
let bytes = try Codec.encode(
    beans: imported.beans.map { Unchanged(carriedBeanJSON: $0.rawJSON) },
    recipes: imported.recipes.map { NewDose(grams: 18, carriedRecipeJSON: $0.rawJSON) })
let url = try CoffeeJSON.ShareLink.shareURL(forEncodedDocument: bytes, host: "yourapp.example")
```

Every member but `coffee` goes out as it came in. A `ratio` the recipe states
stays as it was, and a reader goes by the weights. The new document has no
tastings. [Carry-raw](#carry-raw-edit-a-subset-without-rewriting-the-document)
explains the owned keys.

## What this package models

This package models every field the 1.4 schema declares, on every
object it defines: `Document` · `Generator` · `Recipe` · `Grind` · `Step` ·
`Bean` · `Origin` · `OriginItem` · `Altitude` · `RestDays` · `Tasting` ·
`PerceivedAxes` · `MeasuredCup` · `Gear` · `Party` · `Filter` · `Addition` ·
`Quantity`. It models each entity's `localizations` with them. One `Party`
covers every credit the schema defines — a recipe's `author`, a bean's
`roaster`, an origin item's `producers` — so a consumer renders all three with
one code path.

That list is true of the commit you hold, not a promise about later versions. A
field it does not name is not lost: an unknown field is ignored on decode, per
the spec's forward-compatibility contract, and a recipe's and a coffee's whole
wire object is carried in `rawJSON` (`ImportedRecipe.rawJSON`,
`ImportedBean.rawJSON`), so a consumer can round-trip fields the typed layer
does not model. A tasting has none: nothing re-emits one.

`rawJSON` is the same JSON, not the same bytes. Every member and every value is
kept. Key order, whitespace and the spelling of a number are not: a number is
written as the shortest decimal that reads back to the same value, so `93.2`
stays `93.2`, and `93.20` becomes `93.2`. A number with more digits than a
`Double` holds stays as written.

### A dated field is a day, not an instant

`roast_date` and `date_published` project as `CalendarDay` — `year` / `month` /
`day`, and no time. Its own doc comment carries why a `Date` cannot say what a
dated field says.

```swift
bean.roastDate?.iso8601                     // "2026-06-20" — the wire spelling, to re-emit
bean.roastDate?.date(in: .current)          // the reader's own midnight, asked for explicitly
CalendarDay(pickedDate, in: .current)       // the inverse: which day that instant is, `nil` if none
CalendarDay(year: 2026, month: 6, day: 20)  // failable, on the same rule as the wire spelling
```

The consumer makes either conversion with its own calendar. The calendar is a
parameter both ways because it decides which day an instant is. A day
the calendar does not have — `2026-02-31`, `2026-13-45` — reads as absent rather
than as the date Foundation would normalize it into.

### A quantity can state a window

`Quantity` carries `value` **or** `min`/`max`, and the window is the author's
number:

- `grams` / `celsius` / `bar` / `milliliters` return `nil` for a window. They
  never invent a midpoint.
- `minGrams` / `maxGrams` (and the `celsius` / `bar` / `milliliters`
  equivalents) read the bounds.
- `midpointGrams` / `midpointCelsius` / `midpointBar` / `midpointMilliliters`
  vend the midpoint on its own, for a consumer that must label it as derived.
- `effectiveGrams` returns the stated value, or the midpoint when there is only
  a window. `effectiveCelsius` / `effectiveBar` / `effectiveMilliliters` are the
  same rule on the other three.

`ImportedRecipe` is a brew model and needs one number, so it uses the midpoint
and records which quantities it derived in `derivedQuantities`. **A surface that
shows a derived number must say so**, or show the window itself from `rawJSON`.

A brew time is different, because one is not needed to read the recipe. Where the
source prints a window, `finishWindowSeconds` holds it and `finishSeconds` stays
`nil`, with no midpoint. A timer that needs one end runs to the window's `max`,
or to `min` where there is no `max`.

Brew water is the one quantity a publisher can state by volume (`milliliter`),
and for it the format counts 1 mL as 1 g: a convention, not a measurement of
hot water. A recipe gives the water two ways, and you pick the one for the job:

- `water` is the quantity as stated, with its unit: `225 mL` stays
  `milliliter`, a window stays a window. Store this one, and write it when you
  share the recipe again, because the file keeps the unit its author wrote.
- `waterNominalGrams` is the mass to brew, scale and compare with: 225 for
  225 mL and for 225 g. Every reader derives the same figure, so never write it
  back as `gram` for water stated in milliliters.

So 15 g of coffee to 225 mL of water reads `ratio == 15`, and a `ratio` of 16
stated beside them is recomputed to 15, as it is beside a mass.
`waterStatedByVolume` and `waterMilliliters` remain as shorthands for a volume.
`waterGrams` is deprecated: it is `nil` for water in milliliters.

A pour step's `to_water` may be a volume too, so
`ImportedPourStep.cumulativeWater` is a `WaterTarget`: `.grams` for a mass (an
ounce arrives in grams) and `.milliliters` for a volume. `nominalGrams` reads
either case as a mass on the same count, for a timer on a scale or for the
water one pour adds: from a target of 45 g to one of 225 mL is 180.

The count is for brew water alone. A dose, a yield or an addition in
milliliters is in a unit the format does not give it, and reads as absent.

### A translation lines up with its steps, or it is discarded

`localizations` carries the publisher's own wording in other languages, keyed by
BCP-47 tag — `RecipeLocalization` on a recipe, `BeanLocalization` on a coffee.
Wording only. Per-step wording is **positional**, so read it through
`steps(pairedWith:)` rather than indexing `steps`:

```swift
let recipe = try JSONDecoder().decode(Document.self, from: bytes).recipes?.first
let english = recipe?.localizations?["en"]

english?.steps(pairedWith: recipe?.steps)?[1].instruction   // nil-safe pairing
```

That returns `nil` when the two disagree on length: the whole array is discarded
rather than zipped to the shorter one.

### The format's token sets have a typed view

Every set the schema closes has a type here: `KnownBrewMethod` ·
`KnownStepKind` · `KnownGrindSize` · `KnownFilterMaterial` · `KnownProcess` ·
`KnownRoastLevel` · `KnownBeanForm` · `KnownPreferredExtraction` ·
`KnownOriginType` · `KnownPartyType` · `QuantityBasis`, and one per kind of
measurement for the units: `KnownMassUnit` · `KnownWaterUnit` ·
`KnownTemperatureUnit` · `KnownPressureUnit` · `KnownAltitudeUnit`.
`KnownAdditionType` and `KnownProducerRole` view an **open registry** instead,
so they name the tokens the spec recommends and no more.

```swift
recipe.method.flatMap(KnownBrewMethod.init(rawValue:))   // "pour_over" → .pourOver
bean.process?.map(KnownProcess.init(rawValue:))          // ["anaerobic", "koji_natural"] → [.anaerobic, nil]
```

They are **views, never gates**: `init?(rawValue:)` is the only way to read one,
every wire field stays a free `String` — or a free `[String]` where the format
states a set, so a list maps in one call and an unrecognized member keeps its
place. An unrecognized token round-trips verbatim and reads as `nil` here. `nil`
means *outside this set* and nothing more, never a folded `other`, which would
report a token the producer did not write. Where the spec states a per-field
*fallback*, the consumer applies it at the point of display, over the wire field
itself.

An **absent** field is not an unrecognized one. Where the format defines what
absent means, this package vends the answer: `KnownStepKind.whenUnstated`
is `.pour` and `QuantityBasis.whenUnstated` is `.water`, both from the schema's
own `default`. `drying_method`, `certifications` and `varietals` get no view at
all, because the schema closes no set for them.

Each unit set bridges to Foundation — `KnownMassUnit.gram.foundationUnit` is
`UnitMass.grams`. `KnownWaterUnit` bridges to a two-case answer, mass or volume,
because the format defines no conversion between them and `Measurement` would
otherwise return a number for one.

The localized name for a token is yours, and so is every rendered figure: this
package ships no resources, no `MeasurementFormatter` and no locale. The suite
compares each view against the published schema and walks the schema for a
closed set no type here vends, so a transcription slip fails rather than
degrading quietly.

### Gear names a family, and the registry names the product

A registry `id` names a product family, and `variant` names one member of it.
For example, `hario-v60` covers every V60, and `02` is one variant. This
package ships the registry's own labels, so a known id has a name:

```swift
recipe.brewer?.id        // "hario-v60"
recipe.brewer?.variant   // "02"
recipe.brewerLabel       // "Hario V60 02": the registry's label, the variant beside it
```

`grinder` and `basket` work the same way, and `grindDescription` composes the
grinder the same way. For `custom` and an id the registry does not carry, a
stated `label` is shown as written, then `brand` and `model`, then the id
itself. To show a known id in your own locale, pass your own labels:

```swift
recipe.brewer?.displayLabel(using: ["hario-v60": "ハリオ V60"])   // "ハリオ V60 02"
```

### A document that breaks a producer rule is still read

The specification has a consumer read a document that breaks a producer rule,
and names what it reads
([Versioning § Repairs](https://coffeejson.org/docs/spec/07-versioning.md#repairs)).
`Codec` reads it that way. Your own `JSONDecoder` on a wire type does the first
two of these, and the rest is the work of `Codec` on what the wire type holds:

- **A member of the wrong JSON type is ignored**, as an unknown member is, at
  any depth: a bean whose `process` is `"washed"` and not `["washed"]` imports
  with no process. An element of the wrong type in a list is ignored and the
  list keeps its others, and an element of `beans`, `recipes` or `tastings` that
  is not an object is ignored and does not count.
- **A number in a grind's `setting` reads as its text**, `22` as `"22"`.
- **Text shown to a person that is empty or whitespace alone reads as absent**,
  and a list drops its blank entries. The wire types and `rawJSON` keep the
  text as written, so a document that you share again loses nothing.
- **A mass, a quantity of brew water or a pressure at or below 0 reads as
  absent.** A step whose `to_water` is such a quantity keeps its place in
  `readOnlySteps` and is not a timed pour. Beside a `value`, a `min` and a `max`
  are not read, in an altitude too.
- **A recipe with no title is read.** `ImportedRecipe.title` is `""` for a title
  that is missing, blank or of the wrong type: show a placeholder of your own.
- **A recipe this model cannot hold is skipped, and listed.** `coffeeGrams` is
  not optional, so a recipe left without its dose has no `ImportedRecipe`, and
  neither has one without both `water` and `ratio` on a water basis, or without
  `yield` on a yield basis. The rest of the document is read:

```swift
let imported = try Codec.decodeDocument(data)
for skipped in imported.skippedRecipes {
    print(skipped.index, skipped.reason)
    // 0 validation(CoffeeJSON.ImportError.Validation.missingRequiredField("coffee"))
}
```

Tell your user that a recipe was left out. When no bean and no recipe is left,
`decodeDocument` throws the first skipped recipe's error.

Text that is not JSON still fails as `not_json`, and so does a number that a
`Double` cannot hold. The schema refuses more than this reader does: it is a
producer's gate. To check a document against it, use
[`CoffeeJSONSchemaTesting`](#the-package-validates-what-it-emits-and-vends-that-gate)
in a test target.

### Carry-raw: edit a subset without rewriting the document

A consumer's typed model is a **projection**, and a projection that re-emits
only its own columns silently rewrites the producer's document: a compound
process becomes one value or none, and several credited parties become one name.
So the recipe and the bean carry their whole wire object on decode, and a model
states which wire keys it is authoritative for:

```swift
struct StoredRecipe: RecipeConvertible {
    var title: String
    var grams: Double
    var rawJSON: Data?
    var isEditable: Bool

    var wireRecipe: Recipe { Recipe(title: title, coffee: .grams(grams), water: .grams(250)) }
    var carriedRecipeJSON: Data? { rawJSON }
    // Per instance: a row the user never edited owns nothing and emits its raw.
    var ownedRecipeKeys: Set<Recipe.WireKey> { isEditable ? [.title, .coffee] : [] }
}

let bytes = try Codec.encode(recipes: rows)      // beans: and tastings: too
```

An **owned** key is authoritative from the typed value: present wins, absent
strips, so no stale value leaks. Every other raw key keeps its value, and an
*unowned* typed key never overwrites the raw. Ownership is the single
authority. That is the format's fidelity contract — *an edit-and-re-share never
drops a field the editor did not touch*.

`BeanConvertible` is the same three requirements for a coffee. Both collections
default to empty. `generator` is an envelope member you pass to the call rather
than an owned key, because the software that wrote a document names itself once
for the file.

**This call is the export seam**, and `Codec.encode(_:)` — the typed projection
alone, no raw — is the only other way out. For a link, encode and then build:

```swift
let url = try ShareLink.shareURL(forEncodedDocument: bytes, host: host)
```

### How a cup is recorded

A `Tasting` is how one brewed cup turned out: the format's third top-level
collection. `rating`, `perceived`, and `descriptors` are one person's impression
of one occasion. `measured` is what an instrument read. **A consumer must never
present one as the other.** A document of tastings alone is `.emptyDocument`.

`ImportedTasting.extractionYieldPercent` is this package doing the arithmetic
the spec states and asks consumers to do: from the tasting's own weighed yield
when it states one, and from the referenced recipe's target otherwise. It is
`nil` whenever an input is missing, or when the weighed yield cannot be used,
rather than a guess.

Bean↔recipe **association** is resolved per the spec's envelope rule, by
`ImportedDocument.associatedBean(forRecipeAt:)`,
`associatedRecipe(forTastingAt:)` and `associatedBean(forTastingAt:)` — each
one's doc comment states which reference wins and what co-location covers. An
unresolved reference means unlinked, never an error.

`Codec.encode` emits `id` / `bean_ref` / `recipe_ref` in Unicode NFC, on every
collection, because the reference match is byte-exact.

### The package validates what it emits, and vends that gate

Coverage says the typed layer can *read* every key the schema declares. It says
nothing about what the encoder *writes*, and a reference implementation that
cannot answer "does what I emit conform?" is asserting its own correctness.

So the package ships a second library product, **`CoffeeJSONSchemaTesting`**,
and runs every emit path through it: the typed encoder, the re-emit, and a built
share link's payload. It holds a dependency-free draft-2020-12 **subset**
validator — exactly the keywords this schema uses — and a keyword it does not
implement is **an error, never skipped**, because a skipped keyword is a rule
the schema states and nothing enforces.

**It is for test targets only** — never link it into a shipping target:

```swift
// Package.swift — in the test target, not the library.
.testTarget(name: "MyAppTests", dependencies: [
    .product(name: "CoffeeJSONSchemaTesting", package: "coffeejson-swift"),
])
```

```swift
import CoffeeJSONSchemaTesting

@Test("what this app emits conforms", .enabled(if: SchemaSource.isAvailable))
func emitConforms() throws {
    let validator = SchemaValidator(schema: try #require(SchemaSource.root))
    #expect(validator.validate(try JSONSerialization.jsonObject(with: bytes)).isEmpty)
}

@Test("the validator implements every keyword the schema uses",
      .enabled(if: SchemaSource.isAvailable))
func subsetIsComplete() throws {
    #expect(SchemaValidator.unimplementedKeywords(in: try #require(SchemaSource.root)).isEmpty)
}
```

`SchemaSource` finds the schema in a `coffeejson` checkout beside this package,
or wherever `COFFEEJSON_SPEC_DIR` names — set it wherever the layout is not
that. **The schema is not vendored**, here or in your package, for the reason
`SchemaSource`'s own doc comment gives. Gate each test on
`SchemaSource.isAvailable`, as above, so a clone without a spec checkout
**skips** rather than fails. A bundle that can reach no checkout at all — an
app-platform target in a simulator sandbox — parses its own copy and hands it to
`SchemaValidator(schema:)`; that copy's staleness is then yours to gate.

`SchemaSource.file(at:)` reaches any other file of that checkout on the same
terms, and `SchemaSource.scanVectorsPath` names the transport's shared
scan-vector corpus, which this package's own suite executes. A consumer that
implements its own link intake runs the same corpus against it, and then two
conformant consumers agree on whether a given link imports.

### The schema is the gate on what this package models

A field the published schema declares and this package does not name is skipped
silently on decode, and no test here can fail on it. So the coverage check is
CI's job rather than a reviewer's:

```sh
node scripts/check-schema-coverage.mjs ../coffeejson
```

It walks every wire key the schema defines and looks for it **on the type that
owns it**: a `name` declared by some other type does not count. It reports a
`$def` nobody mapped rather than skipping it.

CI reads the spec at a **pinned commit** — the `ref:` in
`.github/workflows/ci.yml`, one per job. To adopt a newer format, move both to
the spec commit you are adopting in the same commit that carries whatever it
asks of this code; an unpinned spec would instead let an upstream change fail a
tree nobody touched.

Test fixtures and samples name real roasters, recipe authors, producers and farms, alongside
their published pages, as attribution. They follow the format corpus's terms: a
named source that wants a reference corrected or removed can open an issue, and
both are honored.

## Local development

To build against a checkout rather than a release, add a path dependency in
your own `Package.swift`:

```swift
.package(path: "../coffeejson-swift")
```

In Xcode, choose **File > Add Package Dependencies > Add Local**. Then select the
`coffeejson-swift` folder.

## Changes

[CHANGELOG.md](CHANGELOG.md) lists what each release changed.

## License

Apache-2.0, see [LICENSE](LICENSE). The schema validator's URI check is
copied from ajv-formats under the MIT license, see [NOTICE](NOTICE). The format
itself (spec prose, schema, fixtures, registries) is CC0 public domain at its
own repo. This package's code carries Apache's standard terms, including the
express patent grant.
