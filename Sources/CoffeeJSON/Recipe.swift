import Foundation

/// A `recipe` object on the wire. Every field is optional at this structural
/// layer; `Codec` enforces which are required. Unknown fields are ignored,
/// which is the forward-compat contract
/// (<https://coffeejson.org/docs/spec/01-overview.md>).
public struct Recipe: Codable, Sendable, Equatable {
    /// Document-scoped identifier, so this recipe can be named from outside the
    /// document and by a tasting's `recipe_ref`. A local label, never a global
    /// id. Emitted in NFC by ``Codec/encode(_:)`` because the match is
    /// byte-exact.
    public var id: String?
    public var title: String?
    /// How the coffee is brewed — the closed vocabulary ``KnownBrewMethod``
    /// names, as a free string so an unrecognized token round-trips. Descriptive
    /// only. A consumer keys on ``basis``.
    public var method: String?
    /// The structural discriminator (`"water"` | `"yield"`), kept as the raw wire
    /// string; `Codec` resolves it into a ``QuantityBasis``.
    public var basis: String?
    public var brewer: Gear?
    public var coffee: Quantity?
    public var water: Quantity?
    /// Beverage mass out, before any addition joins it — the yield-basis
    /// counterpart to `water`.
    public var yield: Quantity?
    public var ratio: Double?
    public var waterTemp: Quantity?
    /// For espresso-style brews, in canonical bar.
    public var pressure: Quantity?
    public var preinfusionSeconds: Double?
    public var grind: Grind?
    /// The filter basket (espresso).
    public var basket: Gear?
    public var filter: Filter?
    public var steps: [Step]?
    public var finishSeconds: Double?
    /// The window in which the source says the whole brew finishes, where it
    /// prints one. It stands beside ``finishSeconds``, which stays one time.
    public var finishWindowSeconds: FinishWindow?
    public var lang: String?
    /// The publisher's **own** translations, keyed by BCP-47 tag. Wording only —
    /// quantities, gear and enums are the recipe and never vary by language.
    public var localizations: [String: RecipeLocalization]?
    /// Long-form guidance: character, tips, troubleshooting.
    public var notes: String?
    /// Liquids added beyond the brew `water`. `ratio` stays water/coffee.
    public var additions: [Addition]?
    /// Who authored this recipe — attribution that must survive re-share.
    public var author: Party?
    /// Where this recipe was originally published (schema.org `isBasedOn`) —
    /// distinct from the document's `generator`, which is software provenance,
    /// and from `author.url`.
    public var basedOn: String?
    public var images: [String]?
    /// One- or two-sentence summary — the preview text, distinct from `title`
    /// (the name) and `notes` (long-form guidance).
    public var description: String?
    /// ISO calendar date this recipe was first published — distinct from the
    /// coffee's `roast_date`.
    public var datePublished: String?
    /// The `id` of the bean this recipe is for — an **exact, case-sensitive**
    /// match. An unresolved reference leaves the recipe unlinked, never fails,
    /// and never falls back to co-location. Emitted in NFC by
    /// ``Codec/encode(_:)``, because the match is byte-exact.
    public var beanRef: String?
    /// The producer's recommended brew, typically the roaster's pick for the
    /// associated coffee. Absent and `false` are spec-equivalent.
    public var recommended: Bool?

    /// Every key this package models on a wire `recipe` object. Public so a
    /// consumer can name wire keys without string literals. `Codable` synthesis
    /// reads this same type, so the two cannot name different key sets.
    public enum WireKey: String, CodingKey, CaseIterable, Sendable {
        case id, title, method, basis, brewer, coffee, water, yield, ratio
        case waterTemp = "water_temp"
        case pressure
        case preinfusionSeconds = "preinfusion_s"
        case grind, basket, filter, steps
        case finishSeconds = "finish_s"
        case finishWindowSeconds = "finish_window_s"
        case lang, localizations, notes, additions, author
        case basedOn = "based_on"
        case images, description
        case datePublished = "date_published"
        case beanRef = "bean_ref"
        case recommended
    }

    typealias CodingKeys = WireKey

    public init(
        id: String? = nil,
        title: String? = nil,
        method: String? = nil,
        basis: String? = nil,
        brewer: Gear? = nil,
        coffee: Quantity? = nil,
        water: Quantity? = nil,
        yield: Quantity? = nil,
        ratio: Double? = nil,
        waterTemp: Quantity? = nil,
        pressure: Quantity? = nil,
        preinfusionSeconds: Double? = nil,
        grind: Grind? = nil,
        basket: Gear? = nil,
        filter: Filter? = nil,
        steps: [Step]? = nil,
        finishSeconds: Double? = nil,
        finishWindowSeconds: FinishWindow? = nil,
        lang: String? = nil,
        localizations: [String: RecipeLocalization]? = nil,
        notes: String? = nil,
        additions: [Addition]? = nil,
        author: Party? = nil,
        basedOn: String? = nil,
        images: [String]? = nil,
        description: String? = nil,
        datePublished: String? = nil,
        beanRef: String? = nil,
        recommended: Bool? = nil
    ) {
        self.title = title
        self.id = id
        self.method = method
        self.basis = basis
        self.brewer = brewer
        self.coffee = coffee
        self.water = water
        self.yield = yield
        self.ratio = ratio
        self.waterTemp = waterTemp
        self.pressure = pressure
        self.preinfusionSeconds = preinfusionSeconds
        self.grind = grind
        self.basket = basket
        self.filter = filter
        self.steps = steps
        self.finishSeconds = finishSeconds
        self.finishWindowSeconds = finishWindowSeconds
        self.lang = lang
        self.localizations = localizations
        self.notes = notes
        self.additions = additions
        self.author = author
        self.basedOn = basedOn
        self.images = images
        self.description = description
        self.datePublished = datePublished
        self.beanRef = beanRef
        self.recommended = recommended
    }
}

/// A whole brew's time as its source prints it, "25 to 30 seconds", in seconds
/// from brew start: the same moment as ``Recipe/finishSeconds``, as a window. At
/// least one bound is stated: "no longer than 3:00" is a ``max`` alone. The
/// window is the author's number, so a consumer shows it as a window. A timer
/// that needs one end runs to ``ImportedRecipe/finishSeconds`` where it is
/// stated, otherwise to ``max``, or to ``min`` without one, and never shows that
/// end as the author's one time.
public struct FinishWindow: Codable, Sendable, Equatable, Hashable {
    /// Seconds before which the source does not expect the brew to finish.
    public var min: Double?
    /// Seconds by which the source expects the brew to have finished.
    public var max: Double?

    public init(min: Double? = nil, max: Double? = nil) {
        self.min = min
        self.max = max
    }
}

/// The brew methods the spec defines — a typed **view** over ``Recipe/method``,
/// never a gate on it. Read one with `init?(rawValue:)`: a token outside the set
/// reads as `nil`. It is never folded into ``other``, which is a method a
/// producer writes.
///
/// The set is what the format defines, not what a product must offer. A consumer
/// may present a subset, and it supplies the localized name for each token —
/// this package ships no resources.
public enum KnownBrewMethod: String, Sendable, Equatable, CaseIterable {
    case pourOver = "pour_over"
    case immersion
    case aeropress
    case frenchPress = "french_press"
    case moka
    case coldBrew = "cold_brew"
    case siphon
    case cezve
    case drip
    case capsule
    case espresso
    case other
}

/// A piece of equipment: a brewer, a grinder, or a basket. `id` is a registry
/// slug that names a product family, or `"custom"`. A consumer must not fail on
/// an unknown `id`: it uses `label`, then `brand` and `model`, then the id.
///
/// For a known `id`, the registry gives the brand and model, so a producer
/// omits them and writes ``variant`` and ``label``: the label is what a reader
/// whose registry lacks the `id` shows. ``Codec/encode(_:)`` fills an absent
/// label from the registry. Render one with ``displayLabel(using:)``.
public struct Gear: Codable, Sendable, Equatable, Hashable {
    public var id: String?
    /// The brand, for gear that is not in the registry.
    public var brand: String?
    /// The model, for gear that is not in the registry. A size or generation
    /// goes in ``variant``.
    public var model: String?
    /// Which member of the family this is, as the maker writes it. For example,
    /// a size (`02`), a material, or a generation (`Gen 2`).
    public var variant: String?
    public var label: String?

    public init(
        id: String? = nil,
        brand: String? = nil,
        model: String? = nil,
        variant: String? = nil,
        label: String? = nil
    ) {
        self.id = id
        self.brand = brand
        self.model = model
        self.variant = variant
        self.label = label
    }
}

extension Gear {
    /// This gear as one display string. Pass your own labels to show a known ``id``
    /// in your locale; the default is the registry's own neutral label.
    public func displayLabel(
        using labels: [String: String] = GearLabels.forLanguage()
    ) -> String? {
        Codec.gearLabel(self, labels)
    }

    /// This gear as one display string for a reader's language tag, such as
    /// `ja` or `ja-JP`: the name its maker publishes in that language where the
    /// registry has one, else the registry's label, else the stated `label`,
    /// then `brand` and `model`, then the id, with ``variant`` beside it. A `nil`
    /// tag gives the registry's labels alone.
    public func displayLabel(forLanguage tag: String?) -> String? {
        Codec.gearLabel(self, GearLabels.forLanguage(tag))
    }
}

extension Grind {
    /// The grind as one display string for a reader's language tag, e.g.
    /// "Comandante C40, 22 clicks (~700µm)": the grinder named as
    /// ``Gear/displayLabel(forLanguage:)`` names it, then the setting as
    /// written, then the microns.
    public func displayDescription(forLanguage tag: String? = nil) -> String? {
        Codec.grindDescription(self, GearLabels.forLanguage(tag))
    }
}

/// The brew filter. Material is the part that affects the cup: paper retains
/// oils and fines, metal lets them through, cloth sits between. The product is
/// usually implied by the brewer, so it is a free label rather than a registry.
///
/// A source that states a *choice* ("either paper or mesh") states no filter, and
/// one that states an *absence* ("a French press doesn't use a paper filter") is
/// stating the metal mesh positively. Both are producer-side calls.
public struct Filter: Codable, Sendable, Equatable, Hashable {
    /// `paper` · `metal` · `cloth` · `other`. A free string on the wire, so a
    /// producer's unrecognized value round-trips verbatim.
    /// ``KnownFilterMaterial`` is the typed view over this field.
    public var material: String?
    /// The filter as the source names it, when that says more than the material
    /// — a product ("V60-02"), a form (a tea bag), or the brewer's own part.
    public var label: String?

    public init(material: String? = nil, label: String? = nil) {
        self.material = material
        self.label = label
    }
}

/// The filter materials the spec defines — a typed **view** over
/// ``Filter/material``, never a gate on it. Read one with `init?(rawValue:)`: a
/// token outside the set reads as `nil`. It is never folded into ``other``,
/// which is a material a producer writes. A consumer that wants every token in
/// one category applies the spec's fallback itself, where the token is shown.
public enum KnownFilterMaterial: String, Sendable, Equatable, CaseIterable {
    case paper
    case metal
    case cloth
    case other
}

/// Structured grind. `setting` is free text on the sender's own grinder ("22
/// clicks") and is never coerced to a number; `microns_approx` is the only
/// roughly-portable axis and is explicitly approximate.
public struct Grind: Codable, Sendable, Equatable {
    public var grinder: Gear?
    public var setting: String?
    public var micronsApprox: Double?
    /// Qualitative coarseness on the standard perceptual scale — the vocabulary
    /// ``KnownGrindSize`` names. A free string on the wire, so a value outside
    /// the scale degrades to *unstated* for that axis instead of failing the
    /// decode, and the sender's own `setting` is then what a reader prefers.
    public var size: String?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case grinder, setting
        case micronsApprox = "microns_approx"
        case size
    }

    public init(
        grinder: Gear? = nil,
        setting: String? = nil,
        micronsApprox: Double? = nil,
        size: String? = nil
    ) {
        self.grinder = grinder
        self.setting = setting
        self.micronsApprox = micronsApprox
        self.size = size
    }

    /// Hand-written for `setting` alone: a number there reads as its text, as a
    /// plain decimal.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        grinder = try c.decodeIfPresent(Gear.self, forKey: .grinder)
        setting = try c.decodeIfPresent(String.self, forKey: .setting)
            ?? c.decodeIfPresent(Double.self, forKey: .setting).map(plainDecimal)
        micronsApprox = try c.decodeIfPresent(Double.self, forKey: .micronsApprox)
        size = try c.decodeIfPresent(String.self, forKey: .size)
    }
}

/// The grind sizes the spec defines — a typed **view** over ``Grind/size``,
/// never a gate on it. Read one with `init?(rawValue:)`: a token outside the
/// scale reads as `nil`, which is also the whole answer here — the scale has no
/// catch-all member, and a size the format does not define leaves the grinder's
/// own ``Grind/setting`` as what a reader prefers.
///
/// Declared coarsest-last, so `allCases` is the perceptual scale in order.
public enum KnownGrindSize: String, Sendable, Equatable, CaseIterable {
    case extraFine = "extra_fine"
    case fine
    case mediumFine = "medium_fine"
    case medium
    case mediumCoarse = "medium_coarse"
    case coarse
    case extraCoarse = "extra_coarse"
}

/// A single brew step. `kind` defaults to `pour`; an absent `at_s` means the
/// step is sequential or user-paced. Array order is authoritative.
///
/// `to_water` is the **cumulative** brew water poured by the end of this step —
/// pour *up to* this amount, not the amount added.
public struct Step: Codable, Sendable, Equatable {
    /// What this step does — the closed vocabulary ``KnownStepKind`` names, as a
    /// free string so an unrecognized token round-trips. Absent means `pour`.
    public var kind: String?
    public var atSeconds: Double?
    public var toWater: Quantity?
    public var instruction: String?
    public var label: String?
    /// How long this step's action takes, in seconds — distinct from `at_s`,
    /// which is when it is cued. With this step's share of the pour it gives a
    /// pour rate, which is why a publisher states it.
    public var actionDurationSeconds: Double?

    enum CodingKeys: String, CodingKey {
        case kind
        case atSeconds = "at_s"
        case toWater = "to_water"
        case instruction, label
        case actionDurationSeconds = "action_duration_s"
    }

    public init(
        kind: String? = nil,
        atSeconds: Double? = nil,
        toWater: Quantity? = nil,
        instruction: String? = nil,
        label: String? = nil,
        actionDurationSeconds: Double? = nil
    ) {
        self.kind = kind
        self.atSeconds = atSeconds
        self.toWater = toWater
        self.instruction = instruction
        self.label = label
        self.actionDurationSeconds = actionDurationSeconds
    }
}

/// The step kinds the spec defines — a typed **view** over ``Step/kind``, never
/// a gate on it. Read one with `init?(rawValue:)`: a token outside the set reads
/// as `nil`. It is never folded into ``other``, which is a kind an author
/// writes.
///
/// An **absent** kind is not an unrecognized one. The format defines what it
/// means, which is ``whenUnstated``.
public enum KnownStepKind: String, Sendable, Equatable, CaseIterable {
    case pour
    case bloom
    case prep
    case wait
    case stir
    case flip
    case valveOpen = "valve_open"
    case valveClose = "valve_close"
    case press
    case drawdown
    case distribute
    case tamp
    case pull
    case other

    /// What the format means by an **absent** `kind`: ``pour``. Declared by the
    /// schema (`$defs/step/properties/kind`, `"default": "pour"`) and by the
    /// recipe spec, so it is the format's answer and not a reader's guess —
    /// vended here so every reader applies the same one.
    ///
    /// A default, never a fold. ``Step/kind`` stays an optional free string, so
    /// an absent field (this value) stays distinguishable from a present one
    /// outside the set (`nil` from `init?(rawValue:)`, with the sender's own
    /// word still on the wire).
    public static let whenUnstated: KnownStepKind = .pour
}

/// One locale's wording for a recipe — the publisher's own translation, keyed in
/// ``Recipe/localizations`` by BCP-47 tag.
///
/// Every member is optional: a publisher who translated only the title states
/// only the title, and an absent field falls back to the base recipe's. No
/// quantities, no gear and no enums, because a translation that changed a dose
/// would be a different recipe rather than the same one in another language.
public struct RecipeLocalization: Codable, Sendable, Equatable {
    public var title: String?
    public var description: String?
    public var notes: String?
    /// Per-step wording, **positional** against the base recipe's `steps`: entry
    /// *i* translates step *i*. Use ``steps(pairedWith:)`` rather than indexing
    /// this directly — a length mismatch must not pair an instruction with the
    /// wrong pour.
    public var steps: [StepLocalization]?

    public init(
        title: String? = nil,
        description: String? = nil,
        notes: String? = nil,
        steps: [StepLocalization]? = nil
    ) {
        self.title = title
        self.description = description
        self.notes = notes
        self.steps = steps
    }

    /// This localization's step wording aligned to `baseSteps`, or `nil` when the
    /// two disagree on length.
    ///
    /// The spec requires equal lengths and discards the whole array on a
    /// mismatch. An untranslated step is only unhelpful, while step 3's
    /// instruction shown against step 2's pour is wrong, so this returns `nil`
    /// and never a partial zip.
    public func steps(pairedWith baseSteps: [Step]?) -> [StepLocalization]? {
        guard let steps, steps.count == (baseSteps?.count ?? 0) else { return nil }
        return steps
    }
}

/// One step's wording in one locale. Timing and water targets are never here —
/// they are the brew, identical in every language.
public struct StepLocalization: Codable, Sendable, Equatable {
    public var instruction: String?
    public var label: String?

    public init(instruction: String? = nil, label: String? = nil) {
        self.instruction = instruction
        self.label = label
    }
}
