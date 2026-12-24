import Foundation

/// Wire DTO → `Imported*` projection: the format's *semantics* half, as against
/// the envelope reading in `Codec.swift`. Unit canonicalization, the quantities
/// a recipe needs, window midpointing and step mapping live here.
extension Codec {
    // ECMA-262's `\s` spelled out, and not `.whitespacesAndNewlines`, which counts
    // U+0085 and U+200B and not U+FEFF: a title is blank exactly when the
    // schema's `\S` fails.
    static let schemaWhitespace = CharacterSet(
        charactersIn: "\t\n\u{000B}\u{000C}\r \u{00A0}\u{1680}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}")
        .union(CharacterSet(charactersIn: "\u{2000}"..."\u{200A}"))

    static func importedRecipe(from wire: Recipe) throws(ImportError) -> ImportedRecipe {
        // A recipe with no title, or a blank one, is read: a title carries
        // nothing a brew needs, and the consumer shows a placeholder of its own.
        let title = nonEmpty(wire.title) ?? ""

        // Required, in canonical grams; an unrecognized unit reads as absent, and
        // representable-range bounds are a *consumer* policy. A stated window
        // midpoints and records that in `derivedQuantities` — refusing the recipe
        // would lose a document the format carries perfectly well.
        var derived: DerivedQuantities = []
        let coffee = wire.coffee?.positive
        guard let coffeeGrams = coffee?.effectiveGrams else {
            throw ImportError.validation(.missingRequiredField("coffee"))
        }
        derived.insert(.coffee, ifWindow: coffee)

        // Which of water and yield is required depends on basis, which is
        // authoritative and defaults to `water`. An unrecognized value never
        // fails on the value itself: the effective basis derives from the
        // quantities present, the spec's derive rule, so a newer-major or
        // malformed sender degrades to what its data supports instead of a
        // spurious missing-water error. The order is the spec's, because a
        // water-basis recipe MAY state a yield too and a bare which-is-present
        // test would read one as a shot: water or ratio first, then yield.
        let statedWater = wire.water?.positive.flatMap {
            $0.hasMagnitude && KnownWaterUnit(rawValue: $0.unit) != nil ? $0 : nil
        }
        let yield = wire.yield?.positive
        let basis: QuantityBasis
        if let raw = wire.basis {
            basis = QuantityBasis(rawValue: raw)
                ?? ((statedWater == nil && wire.ratio == nil && yield != nil) ? .yield : .water)
        } else {
            basis = .whenUnstated
        }

        // The yield reads the same way whatever the basis; only whether it is
        // required differs, which the yield-basis branch below states.
        let statedYield = yield?.effectiveGrams
        derived.insert(.yield, ifWindow: yield)

        let water: Quantity?
        let waterGrams: Double?
        let yieldGrams: Double?
        let ratio: Double?
        let waterStatedByVolume: Bool
        let waterMilliliters: Double?
        if basis == .yield {
            guard let y = statedYield else { throw ImportError.validation(.missingRequiredField("yield")) }
            yieldGrams = y
            water = nil
            waterGrams = nil                        // a shot states no brew water
            // Nor a `ratio`, which is water to coffee: one stated here is ignored.
            ratio = y / coffeeGrams
            waterStatedByVolume = false
            waterMilliliters = nil
        } else if let stated = statedWater {
            // Not a milliliter case inside `effectiveGrams`: the format counts
            // 1 mL as 1 g for brew water and for nothing else, and
            // `effectiveGrams` also reads a dose, a yield and an addition.
            let w = stated.effectiveGrams ?? stated.effectiveMilliliters
            derived.insert(.water, ifWindow: stated)
            water = stated
            waterGrams = stated.effectiveGrams
            waterStatedByVolume = stated.unit == KnownWaterUnit.milliliter.rawValue
            waterMilliliters = waterStatedByVolume ? stated.effectiveMilliliters : nil
            yieldGrams = statedYield                // a water-basis doc may still carry a measured yield
            // The measurements are authoritative, by volume as by mass, so a
            // stated `ratio` beside them is not read.
            ratio = w.map { $0 / coffeeGrams }
        } else if let stated = wire.ratio, stated.isFinite, stated > 0 {
            // Of `water` and `ratio` a recipe needs one, not both: the dose is
            // required either way, so each fixes the other, and only a recipe
            // carrying neither is invalid. Stated water wins where both appear
            // (the branch above) — it is what the publisher measured, where a
            // ratio is what they intended.
            //
            // Nothing is estimated: 20 g at 1:15 is exactly 300 g. A
            // windowed dose is the one place a midpoint enters, and scaling by a
            // constant carries it through, so `.water` says a midpoint is in it
            // while `.ratio` stays clear — the ratio was stated, not computed.
            waterGrams = coffeeGrams * stated
            water = coffee.map { dose in
                Quantity(value: dose.value.map { $0 * stated }, min: dose.min.map { $0 * stated },
                         max: dose.max.map { $0 * stated }, unit: dose.unit)
            }
            // The flag reads `coffee`, not `water`, because the midpoint enters
            // through the dose.
            if coffee?.isWindow == true { derived.insert(.water) }
            waterStatedByVolume = false
            waterMilliliters = nil
            yieldGrams = statedYield
            ratio = stated
        } else {
            // Neither a usable water nor a ratio that states a proportion: a
            // zero, a negative or an unreadable one fixes nothing. This is the
            // recipe the schema calls invalid.
            throw ImportError.validation(.missingRequiredField("water"))
        }

        let waterTemp = wire.waterTemp?.asRead
        let pressure = wire.pressure?.positive
        derived.insert(.waterTemperature, ifWindow: waterTemp)
        derived.insert(.pressure, ifWindow: pressure)

        let (pours, readOnly, stepIsPour, derivedWater) = pourSteps(from: wire.steps)
        if derivedWater { derived.insert(.steps) }
        // A ratio computed from midpointed operands is itself derived.
        if basis == .yield {
            if yield?.isWindow == true || coffee?.isWindow == true {
                derived.insert(.ratio)
            }
        } else if let ratio, ratio != wire.ratio,
                  statedWater?.isWindow == true || coffee?.isWindow == true {
            // Not a stated ratio the windows bear out: it is the author's
            // number, and the one field that couples two windows.
            derived.insert(.ratio)
        }

        let labels = GearLabels.forLanguage()

        var imported = ImportedRecipe(
            id: wire.id,
            title: title,
            coffeeGrams: coffeeGrams,
            waterGrams: waterGrams,
            ratio: ratio,
            waterStatedByVolume: waterStatedByVolume,
            waterMilliliters: waterMilliliters,
            water: water,
            waterTemperatureCelsius: waterTemp?.effectiveCelsius,
            derivedQuantities: derived,
            brewer: shown(wire.brewer),
            basket: shown(wire.basket),
            filter: wire.filter.map { Filter(material: $0.material, label: present($0.label)) },
            grindDescription: grindDescription(wire.grind, labels),
            grinder: shown(wire.grind?.grinder),
            grindSetting: present(wire.grind?.setting),
            grindSize: wire.grind?.size,
            pourSteps: pours,
            finishSeconds: wire.finishSeconds,
            finishWindowSeconds: wire.finishWindowSeconds.flatMap {
                $0.min == nil && $0.max == nil ? nil : $0
            },
            methodSlug: wire.method,
            brewerLabel: gearLabel(wire.brewer, labels),
            micronsApprox: wire.grind?.micronsApprox,
            readOnlySteps: readOnly,
            yieldGrams: yieldGrams,
            pressureBar: pressure?.effectiveBar,
            preinfusionSeconds: wire.preinfusionSeconds,
            basis: basis,
            notes: present(wire.notes),
            additions: (wire.additions ?? []).map {
                // `type` is not optional, so a blank one is "", as a blank title
                // is. Left out instead, the addition would lose its amount.
                Addition(type: present($0.type) ?? "", amount: $0.amount?.positive,
                         temperature: $0.temperature?.asRead, note: present($0.note))
            },
            author: wire.author.flatMap(importedParty(from:)),
            basedOn: wire.basedOn,
            images: wire.images ?? [],
            description: present(wire.description),
            datePublished: wire.datePublished.flatMap(CalendarDay.init(iso8601:)),
            beanRef: wire.beanRef,
            recommended: wire.recommended ?? false)
        // Pours and then read-only steps is the order of a recipe that records
        // none, so it is not recorded: a recipe built by hand with the same
        // members equals this one.
        imported.stepIsPour = stepIsPour.drop(while: { $0 }).contains(true) ? stepIsPour : []
        return imported
    }

    /// Split the wire steps into timed pours and a read-only list. A step becomes
    /// a timed pour when it carries both `at_s` and a usable `to_water` —
    /// scheduled on its **data, not its `kind`**, so any water-bearing kind (a
    /// timed `bloom`, say) is scheduled rather than dropped. A windowed `to_water`
    /// reads as the midpoint and reports it through `derivedWater`.
    ///
    /// A step with no schedulable pair is **surfaced, never dropped** — the
    /// spec's own espresso example is `{"kind": "tamp"}`, and an unmodeled step
    /// is displayed rather than an error. Only a step that states nothing at all
    /// is dropped. Array order is preserved throughout.
    ///
    /// `to_water` is carried through as **cumulative water in the unit it was
    /// stated**: a mass in canonical grams, a volume in milliliters. The two
    /// compare on one scale through ``WaterTarget/nominalGrams``. Rescaling to a
    /// consumer's storage model is the consumer's job.
    private static func pourSteps(
        from steps: [Step]?
    ) -> (pours: [ImportedPourStep], readOnly: [ImportedReadOnlyStep], isPour: [Bool], derivedWater: Bool) {
        guard let steps else { return ([], [], [], false) }
        var pours: [ImportedPourStep] = []
        var readOnly: [ImportedReadOnlyStep] = []
        var isPour: [Bool] = []
        var derivedWater = false
        for step in steps {
            let stated = step.toWater?.positive
            let target = waterTarget(stated)
            if target != nil, stated?.isWindow == true { derivedWater = true }
            if let at = step.atSeconds, let water = target {
                pours.append(ImportedPourStep(
                    atSeconds: at, cumulativeWater: water,
                    label: present(step.label), instruction: nonEmpty(step.instruction),
                    kind: step.kind,
                    actionDurationSeconds: step.actionDurationSeconds))
                isPour.append(true)
            } else {
                let carried = ImportedReadOnlyStep(
                    kind: step.kind,
                    atSeconds: step.atSeconds,
                    cumulativeWater: target,
                    actionDurationSeconds: step.actionDurationSeconds,
                    instruction: nonEmpty(step.instruction),
                    label: nonEmpty(step.label))
                if carried.statesSomething {
                    readOnly.append(carried)
                    isPour.append(false)
                }
            }
        }
        return (pours, readOnly, isPour, derivedWater)
    }

    private static func waterTarget(_ quantity: Quantity?) -> WaterTarget? {
        guard let quantity else { return nil }
        if let grams = quantity.effectiveGrams { return .grams(grams) }
        if let milliliters = quantity.effectiveMilliliters { return .milliliters(milliliters) }
        return nil
    }

    /// Trimmed human text, or `nil` when the document stated only whitespace: a
    /// blank string states nothing, and `title` is trimmed on the same rule.
    static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: schemaWhitespace),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// Whether text a person reads states nothing. The one test for it: an `id`
    /// or a reference is matched byte for byte and is never asked.
    static func isBlank(_ text: String?) -> Bool { nonEmpty(text) == nil }

    /// Human text as written, its outer spaces too, or `nil` for a blank one.
    static func present(_ text: String?) -> String? { isBlank(text) ? nil : text }

    /// A list of human text without its blank entries.
    static func present(_ texts: [String]?) -> [String] { (texts ?? []).filter { !isBlank($0) } }

    /// Gear with its blank names absent. The `id` is matched exactly and is
    /// never asked.
    private static func shown(_ gear: Gear?) -> Gear? {
        gear.map {
            Gear(id: $0.id, brand: present($0.brand), model: present($0.model),
                 variant: present($0.variant), label: present($0.label))
        }
    }

    /// A generator that names no software states nothing, so it is absent.
    static func importedGenerator(from wire: Generator?) -> Generator? {
        guard let wire, let name = present(wire.name) else { return nil }
        return Generator(name: name, version: present(wire.version), url: wire.url)
    }

    /// Whether `text` already names `variant`, bounded so a run of letters or digits
    /// around the match is a different word: the `S` in "Switch" is not a variant.
    private static func names(_ variant: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: variant)
        return text.range(
            of: "(?<![A-Za-z0-9])\(escaped)(?![A-Za-z0-9])",
            options: .regularExpression
        ) != nil
    }

    /// A known `id` resolves to the registry's own label, with `variant` beside it,
    /// because the id is the wire form and the label is what a person reads. Only
    /// `custom` and an unrecognized id use what the producer wrote: the `label` as
    /// written, with `variant` beside it when the label does not name it, then
    /// `brand` and `model`, then the id itself.
    static func gearLabel(_ gear: Gear?, _ labels: [String: String]) -> String? {
        guard let gear else { return nil }
        let id = gear.id ?? ""
        let known = id.isEmpty || id == "custom" ? nil : labels[id]
        if known == nil, let label = gear.label, !isBlank(label) {
            // A stated label often already names the variant, so it is added only
            // when the label leaves it out.
            guard let stated = gear.variant, !isBlank(stated),
                  !names(stated, in: label) else { return label }
            return "\(label) \(stated)"
        }
        let brandModel = [gear.brand, gear.model]
            .compactMap { $0 }.filter { !isBlank($0) }.joined(separator: " ")
        // `custom` marks off-registry gear and is never a product name, so it is
        // the one id never shown as one.
        let base = known ?? (brandModel.isEmpty ? (id == "custom" ? "" : id) : brandModel)
        guard !base.isEmpty else { return nil }
        guard let variant = gear.variant, !isBlank(variant) else { return base }
        return "\(base) \(variant)"
    }

    /// The sender's grind composed into one display string, e.g. "Comandante
    /// C40, 22 clicks (~700µm)". Grinder scales are not portable, so this is
    /// shown as written and never converted.
    static func grindDescription(_ grind: Grind?, _ labels: [String: String]) -> String? {
        guard let grind else { return nil }
        var parts: [String] = []
        if let gear = gearLabel(grind.grinder, labels) { parts.append(gear) }
        if let setting = nonEmpty(grind.setting) { parts.append(setting) }
        var text = parts.joined(separator: ", ")
        if let microns = grind.micronsApprox, microns.isFinite {
            // Not through `Int`, which stops the process on a figure it cannot
            // hold, and the schema sets no upper bound.
            let approx = "~\(plainDecimal(microns.rounded()))µm"
            text = text.isEmpty ? approx : "\(text) (\(approx))"
        }
        return text.isEmpty ? nil : text
    }

    /// Project one wire tasting, deriving extraction yield where the three
    /// inputs exist. `recipes` indexes the already-imported collection, needed only
    /// for the dose and the fallback beverage mass. `statesYield` is whether the
    /// document has a `measured.yield` member at all, one of the wrong type
    /// included, which the typed read cannot tell from an absent one.
    static func importedTasting(
        from wire: Tasting, statesYield: Bool, recipes: ReferenceIndex<ImportedRecipe>
    ) -> ImportedTasting {
        let measuredYieldGrams = wire.measured?.yield?.positive?.grams
        var imported = ImportedTasting(
            id: wire.id,
            recipeRef: wire.recipeRef,
            beanRef: wire.beanRef,
            rating: wire.rating,
            perceivedExtraction: wire.perceived?.extraction,
            perceivedStrength: wire.perceived?.strength,
            descriptors: present(wire.descriptors),
            note: present(wire.note),
            lang: wire.lang,
            tds: wire.measured?.tds,
            measuredYieldGrams: measuredYieldGrams
        )
        let recipe = recipes.referenced(by: wire.recipeRef)
        imported.extractionYieldPercent = extractionYieldPercent(
            tds: wire.measured?.tds,
            beverageGrams: statesYield ? measuredYieldGrams : recipe?.yieldGrams,
            doseGrams: recipe?.coffeeGrams)
        return imported
    }

    /// `(beverage mass × TDS %) ÷ dose`, in percent — the derivation the spec
    /// states and declines to store, so one quantity is never held in two places
    /// that can disagree. `nil` on any missing or non-positive input.
    private static func extractionYieldPercent(
        tds: Double?, beverageGrams: Double?, doseGrams: Double?
    ) -> Double? {
        guard let tds, tds > 0, let doseGrams, doseGrams > 0,
              let beverageGrams, beverageGrams > 0 else { return nil }
        let percent = (beverageGrams * tds) / doseGrams
        return percent.isFinite && percent > 0 ? percent : nil
    }

    /// Map a wire bean to a normalized `ImportedBean`: altitudes → meters,
    /// `roast_date` → ``CalendarDay``, blank human text → absent; everything
    /// else passed through (forward-compat).
    static func importedBean(from wire: Bean) -> ImportedBean {
        ImportedBean(
            id: wire.id,
            name: present(wire.name),
            roaster: wire.roaster.flatMap(importedParty(from:)),
            url: wire.url,
            images: wire.images ?? [],
            origin: importedOrigin(from: wire.origin),
            process: wire.process ?? [],
            dryingMethod: present(wire.dryingMethod),
            varietals: present(wire.varietals),
            roastLevel: wire.roastLevel,
            roastAgtron: wire.roastAgtron,
            restDays: wire.restDays,
            roastDate: wire.roastDate.flatMap(CalendarDay.init(iso8601:)),
            productionRoaster: present(wire.productionRoaster),
            decaf: wire.decaf,
            form: wire.form,
            preferredExtraction: wire.preferredExtraction,
            certifications: present(wire.certifications),
            roasterNotes: present(wire.roasterNotes),
            description: present(wire.description),
            lang: wire.lang)
    }

    /// A party without a non-empty `name` projects as `nil`, and the call site
    /// decides what that means: absent where the format credits one party (an
    /// `author`, a `roaster`), dropped where it credits a list (`producers`).
    /// Attribution metadata never fails an import either way. The name is
    /// trimmed, like `title`.
    private static func importedParty(from wire: Party) -> ImportedParty? {
        guard let name = nonEmpty(wire.name) else { return nil }
        return ImportedParty(name: name, url: wire.url, type: wire.type, role: present(wire.role))
    }

    private static func importedOrigin(from wire: Origin?) -> ImportedOrigin? {
        guard let wire else { return nil }
        return ImportedOrigin(
            type: wire.type,
            items: (wire.items ?? []).map(importedOriginItem(from:)))
    }

    private static func importedOriginItem(from wire: OriginItem) -> ImportedOriginItem {
        ImportedOriginItem(
            name: present(wire.name),
            country: wire.country,
            region: present(wire.region),
            producers: (wire.producers ?? []).compactMap(importedParty(from:)),
            altitude: importedAltitude(from: wire.altitude),
            process: wire.process ?? [],
            varietals: present(wire.varietals),
            harvestTime: present(wire.harvestTime),
            percentage: wire.percentage)
    }

    /// Canonical meters. An absent or unrecognized unit, or an all-empty band,
    /// reads as absent, and beside a `value` the band is not read — the rules
    /// measurements follow.
    private static func importedAltitude(from wire: Altitude?) -> ImportedAltitude? {
        guard let wire, let unit = wire.unit.flatMap(KnownAltitudeUnit.init(rawValue:)) else {
            return nil
        }
        func meters(_ value: Double) -> Double {
            Measurement(value: value, unit: unit.foundationUnit).converted(to: .meters).value
        }
        if let value = wire.value { return ImportedAltitude(valueMeters: meters(value)) }
        guard wire.min != nil || wire.max != nil else { return nil }
        return ImportedAltitude(minMeters: wire.min.map(meters), maxMeters: wire.max.map(meters))
    }
}
