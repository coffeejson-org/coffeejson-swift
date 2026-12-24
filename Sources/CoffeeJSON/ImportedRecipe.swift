import Foundation

/// A validated, canonical-units recipe produced by `Codec.decodeDocument`.
///
/// Pure and consumer-agnostic. Timed pours are carried as ``pourSteps``
/// (cumulative water, in the unit it was stated), and values are *not*
/// range-checked here: a consumer applies its own representable bounds.
public struct ImportedRecipe: Equatable, Hashable, Sendable {
    /// The recipe's document-scoped `id`, when it declared one.
    ///
    /// **Not an identity, which is why this type deliberately does not conform to
    /// `Identifiable`.** The label is optional, two recipes in one document may
    /// state the same one, and the same label in two documents names two
    /// different recipes; `ID` as `String?` would collapse every unnamed recipe
    /// into one. List by **array position** instead, the way this package
    /// addresses them, and mint a durable identity yourself if you need one.
    public var id: String?
    /// The recipe's title, trimmed. `""` for a recipe whose title is missing,
    /// blank or of the wrong type: show a placeholder of your own for it.
    public var title: String
    public var coffeeGrams: Double
    /// The brew water as the document states it, with its unit: the reading to
    /// store, and to write when the recipe is shared again. A window stays a
    /// window, and `milliliter` and `ounce` stay as stated. A recipe that states
    /// only a ratio has the ratio times the dose here, in the dose's unit. `nil`
    /// for a **yield-basis** recipe, which has no brew water to state.
    ///
    /// The file keeps `milliliter` where its author wrote it, so this is the
    /// lossless reading and the default one. The other reference readers name it
    /// `water` too.
    public var water: Quantity? { statedWater }
    // Why not `private(set)` on a stored `water`: its key path stays writable
    // at run time, so the test that pins this could not tell the two apart.
    private var statedWater: Quantity?
    /// The brew water as a mass in canonical grams: the reading to brew with,
    /// to scale and to compare. Water stated in milliliters counts 1 mL as 1 g,
    /// so 225 mL and 225 g both read 225. That is the format's nominal conversion
    /// for brew water, a convention and not a measurement of hot water, and every
    /// reader derives the same figure. A window reads as its midpoint, marked
    /// under ``DerivedQuantities/water``. `nil` only for a **yield-basis**
    /// recipe.
    ///
    /// Never write this back as `gram` for water stated by volume: store and
    /// share ``water``. A consumer's own density model gives an estimate of its
    /// own, shown beside this figure and never used for the ratio, for scaling or
    /// for a comparison.
    public var waterNominalGrams: Double? {
        waterStatedByVolume ? waterMilliliters : statedWaterGrams
    }
    /// Total brew water in canonical grams when the document states it as a
    /// mass or as a ratio, and `nil` when it states it in milliliters or the
    /// recipe is on a yield basis.
    ///
    /// Never substitute zero for `nil`: zero is a quantity a person could pour,
    /// and this is the absence of one.
    @available(*, deprecated, message: """
        Choose the reading you need. waterNominalGrams is the mass to brew and scale with: \
        always present for brew water, grams as stated or milliliters counted 1 to 1. \
        water is the quantity as stated, with its unit: the one to store and to share again. \
        waterGrams is nil for water stated in milliliters.
        """)
    public var waterGrams: Double? {
        get { statedWaterGrams }
        set { statedWaterGrams = newValue }
    }
    private var statedWaterGrams: Double?
    /// Water-to-coffee ratio, or `nil` when this recipe supports none.
    ///
    /// Computed from the dose and the water where the document gives both,
    /// whatever `ratio` it states beside them: the measurements are
    /// authoritative. Water in milliliters divides as its mass in
    /// ``waterNominalGrams`` does. The stated `ratio` is read where the document
    /// gives no water, or a dose that is not positive. Whether the number came
    /// from arithmetic on a midpointed window, and differs from the stated
    /// one, is recorded under ``DerivedQuantities/ratio``.
    public var ratio: Double?
    /// The wire stated brew water **by volume**: ``water`` is in `milliliter`.
    public var waterStatedByVolume: Bool
    /// The stated brew-water volume in milliliters when
    /// ``waterStatedByVolume`` — the author's number, or a stated window's
    /// midpoint. `nil` otherwise.
    public var waterMilliliters: Double?
    public var waterTemperatureCelsius: Double?
    /// Which quantities were **derived from a stated window** rather than
    /// published as points. Empty for a recipe stated entirely in points.
    ///
    /// A publisher who writes "18.5 - 19 grams" stated a window on purpose, and
    /// this projection takes the midpoint. That number is the consumer's model,
    /// not the author's figure — **a surface that shows it must say so**, or
    /// render the window from ``rawJSON``.
    public var derivedQuantities: DerivedQuantities

    /// The brewer as the document states it, without a name that is blank.
    /// Render it with ``Gear/displayLabel(using:)`` to supply your own labels.
    public var brewer: Gear?
    /// The filter basket (espresso), when stated.
    public var basket: Gear?
    /// The brew filter this recipe calls for. A source that offers a choice
    /// states none.
    public var filter: Filter?

    /// The sender's grind as one display string, composed from the grinder, the
    /// setting and the microns. Not a wire field: `grind.setting` is only its
    /// middle term, and ``grindSize`` and ``micronsApprox`` beside it are the
    /// verbatim ones.
    public var grindDescription: String?
    /// The grinder as the document states it. Read it the same way as ``brewer``.
    public var grinder: Gear?
    /// The grinder's setting as the document states it, e.g. `22 clicks`: the
    /// middle term of ``grindDescription``.
    public var grindSetting: String?
    /// Qualitative grind size, verbatim — read it through ``KnownGrindSize``.
    /// Kept out of ``grindDescription`` because it is a vocabulary token a
    /// consumer localizes, not prose the sender wrote.
    public var grindSize: String?
    /// Timed pour steps, in order — `at_s` plus cumulative water, as sent.
    public var pourSteps: [ImportedPourStep]
    /// Drawdown cue, in seconds from the start of the brew.
    public var finishSeconds: Double?
    /// The window the source prints for the whole brew's time. `nil` when the
    /// document states none, or one with no bound. Nothing here is a midpoint: a
    /// recipe that states only the window has no ``finishSeconds``.
    public var finishWindowSeconds: FinishWindow?

    /// Raw `method` slug (e.g. `pour_over`) for display.
    public var methodSlug: String?
    /// The registry's label for a known ``Gear/id`` with ``Gear/variant`` beside
    /// it; for `custom` and an unrecognized id, the stated `label` as written,
    /// then `brand` and `model`, then the id itself.
    public var brewerLabel: String?
    public var micronsApprox: Double?
    /// Every step the brew model could not schedule as a pour, in order —
    /// surfaced as data rather than as a rendered line.
    public var readOnlySteps: [ImportedReadOnlyStep]
    /// For each step that was read, in document order, whether it went to
    /// ``pourSteps``; empty where every pour came before every other step.
    /// Why not one stored list of every step: both lists can be set and are
    /// initializer parameters, so a third would be a second copy of each step
    /// that an edit to either leaves behind.
    var stepIsPour: [Bool] = []
    /// Beverage mass out, before any addition joins it, in canonical grams. Set
    /// on a yield-basis recipe; a water-basis recipe may still carry it when the
    /// sender measured yield.
    public var yieldGrams: Double?
    /// For espresso-style brews, in canonical bar.
    public var pressureBar: Double?
    public var preinfusionSeconds: Double?
    /// Which quantity this recipe is stated in terms of.
    /// ``QuantityBasis/whenUnstated`` when the wire carried no `basis`; an
    /// unrecognized value derives from the quantities present, which is the
    /// spec's derive rule.
    public var basis: QuantityBasis
    public var notes: String?
    /// Liquids added beyond the brew water.
    public var additions: [Addition]
    /// Who authored this recipe — attribution that survives re-share. Absent
    /// when the document carried no author with a usable name.
    public var author: ImportedParty?
    /// Where this recipe was originally published (schema.org `isBasedOn`).
    public var basedOn: String?
    /// An empty wire array reads the same as absent.
    public var images: [String]
    /// The preview text, as against ``notes``.
    public var description: String?
    /// The day this recipe was first published, as its publisher stated it. A
    /// calendar day carries no instant, so a consumer converts it with its own
    /// calendar for display and never formats it as a `Date` in a zone. `nil`
    /// when the wire carried none or an unparseable one, the same rule as a
    /// bean's roast date.
    public var datePublished: CalendarDay?
    /// The `id` of the bean this recipe references, verbatim. Resolve it with
    /// ``ImportedDocument/associatedBean(forRecipeAt:)``: an unresolved reference
    /// means *unlinked*, never an error.
    public var beanRef: String?
    /// Whether the producer marked this the recommended brew. `false` when the
    /// wire carried no value — absent and `false` are spec-equivalent.
    public var recommended: Bool
    /// This recipe's JSON object, or `nil` when the slice could not be
    /// recovered. Carries every key with its value, including ones this type
    /// does not model, so a consumer can round-trip what it would otherwise
    /// drop. Not the bytes as sent: key order and whitespace are not kept, and a
    /// number is written as the shortest decimal with the same value.
    public var rawJSON: Data?

    public init(
        id: String? = nil,
        title: String,
        coffeeGrams: Double,
        waterGrams: Double?,
        ratio: Double?,
        waterStatedByVolume: Bool = false,
        waterMilliliters: Double? = nil,
        water: Quantity? = nil,
        waterTemperatureCelsius: Double? = nil,
        derivedQuantities: DerivedQuantities = [],
        brewer: Gear? = nil,
        basket: Gear? = nil,
        filter: Filter? = nil,
        grindDescription: String? = nil,
        grinder: Gear? = nil,
        grindSetting: String? = nil,
        grindSize: String? = nil,
        pourSteps: [ImportedPourStep] = [],
        finishSeconds: Double? = nil,
        finishWindowSeconds: FinishWindow? = nil,
        methodSlug: String? = nil,
        brewerLabel: String? = nil,
        micronsApprox: Double? = nil,
        readOnlySteps: [ImportedReadOnlyStep] = [],
        yieldGrams: Double? = nil,
        pressureBar: Double? = nil,
        preinfusionSeconds: Double? = nil,
        basis: QuantityBasis = .water,
        notes: String? = nil,
        additions: [Addition] = [],
        author: ImportedParty? = nil,
        basedOn: String? = nil,
        images: [String] = [],
        description: String? = nil,
        datePublished: CalendarDay? = nil,
        beanRef: String? = nil,
        recommended: Bool = false,
        rawJSON: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.coffeeGrams = coffeeGrams
        self.statedWaterGrams = waterGrams
        self.ratio = ratio
        self.waterStatedByVolume = waterStatedByVolume
        self.waterMilliliters = waterMilliliters
        self.statedWater = water
            ?? (waterStatedByVolume ? waterMilliliters.map(Quantity.milliliters) : waterGrams.map(Quantity.grams))
        self.waterTemperatureCelsius = waterTemperatureCelsius
        self.derivedQuantities = derivedQuantities
        self.brewer = brewer
        self.basket = basket
        self.filter = filter
        self.grindDescription = grindDescription
        self.grinder = grinder
        self.grindSetting = grindSetting
        self.grindSize = grindSize
        self.pourSteps = pourSteps
        self.finishSeconds = finishSeconds
        self.finishWindowSeconds = finishWindowSeconds
        self.methodSlug = methodSlug
        self.brewerLabel = brewerLabel
        self.micronsApprox = micronsApprox
        self.readOnlySteps = readOnlySteps
        self.yieldGrams = yieldGrams
        self.pressureBar = pressureBar
        self.preinfusionSeconds = preinfusionSeconds
        self.basis = basis
        self.notes = notes
        self.additions = additions
        self.author = author
        self.basedOn = basedOn
        self.images = images
        self.description = description
        self.datePublished = datePublished
        self.beanRef = beanRef
        self.recommended = recommended
        self.rawJSON = rawJSON
    }
}

/// A pour step's water target, in the unit the author stated it.
///
/// The case says what to show: a target stated in milliliters is shown, and
/// shared again, in milliliters. ``nominalGrams`` is the one scale both cases
/// compare on.
public enum WaterTarget: Equatable, Hashable, Sendable {
    /// Stated as a mass (`gram` or `ounce`), in canonical grams.
    case grams(Double)
    /// Stated as a volume (`milliliter`), as stated.
    case milliliters(Double)

    /// This target as a mass in grams, with 1 mL counted as 1 g: the format's
    /// nominal conversion for brew water, a convention and not a measurement of
    /// hot water. It is the author's number, not an estimate. Use it wherever a
    /// mass is needed: a timer on a scale, the water one pour adds, a
    /// comparison with ``ImportedRecipe/waterNominalGrams``. A consumer's own
    /// density model never replaces it there.
    public var nominalGrams: Double {
        switch self {
        case .grams(let grams): return grams
        case .milliliters(let milliliters): return milliliters
        }
    }
}

/// A single timed pour as it came off the wire: an absolute trigger time and the
/// cumulative brew water poured by the *end* of the step, in the
/// unit it was stated (a consumer clamps or rescales to its own model).
public struct ImportedPourStep: Equatable, Hashable, Sendable {
    public var atSeconds: Double
    public var cumulativeWater: WaterTarget
    public var label: String?
    /// How to pour, not how much ("center then circle"). Carried rather than
    /// pre-rendered so a consumer lays it out itself.
    public var instruction: String?
    /// The wire `kind`, verbatim (`nil` = unstated, which the spec defaults to
    /// `pour`), so a consumer can localize known kinds instead of guessing from
    /// position.
    public var kind: String?
    /// How long the pour runs, where ``atSeconds`` is when it is cued. Against
    /// this step's share of the water it gives a pour rate.
    public var actionDurationSeconds: Double?

    public init(
        atSeconds: Double,
        cumulativeWater: WaterTarget,
        label: String? = nil,
        instruction: String? = nil,
        kind: String? = nil,
        actionDurationSeconds: Double? = nil
    ) {
        self.atSeconds = atSeconds
        self.cumulativeWater = cumulativeWater
        self.label = label
        self.instruction = instruction
        self.kind = kind
        self.actionDurationSeconds = actionDurationSeconds
    }
}

/// A step the brew model could not schedule as a pour — it stated no `at_s`, or
/// no `to_water` in a recognized unit. The spec calls this treatment
/// *read-only*: a consumer shows it, and must never fail on a kind it does not
/// implement.
///
/// Carried member by member rather than rendered to a line, because rendering
/// here would lose content: a `press` or a `wait` carries a duration *because*
/// it moves no water, `kind` is a token a consumer localizes, and `at_s` is a
/// cue it times.
public struct ImportedReadOnlyStep: Equatable, Hashable, Sendable {
    /// The wire `kind`, verbatim. An unrecognized kind is carried, never folded
    /// into a catch-all.
    public var kind: String?
    /// Seconds from brew start at which the document cues this step. `nil` means
    /// sequential or user-paced.
    public var atSeconds: Double?
    /// The cumulative water the document states for this step, as
    /// ``ImportedPourStep/cumulativeWater`` carries it. Set on a step that states
    /// no ``atSeconds`` to schedule it by, and `nil` when the document states no
    /// water for the step in a recognized unit.
    public var cumulativeWater: WaterTarget?
    /// How long this step's action takes — the plunge, the steep, the stir.
    public var actionDurationSeconds: Double?
    public var instruction: String?
    /// The author's customized label, when they set one. Absent for a derived or
    /// default label, which the spec requires publishers to omit so each
    /// consumer renders its own.
    public var label: String?

    public init(
        kind: String? = nil,
        atSeconds: Double? = nil,
        cumulativeWater: WaterTarget? = nil,
        actionDurationSeconds: Double? = nil,
        instruction: String? = nil,
        label: String? = nil
    ) {
        self.kind = kind
        self.atSeconds = atSeconds
        self.cumulativeWater = cumulativeWater
        self.actionDurationSeconds = actionDurationSeconds
        self.instruction = instruction
        self.label = label
    }

    /// A wholly empty step object says nothing and is not carried.
    var statesSomething: Bool {
        kind != nil || atSeconds != nil || cumulativeWater != nil || actionDurationSeconds != nil
            || instruction != nil || label != nil
    }
}

/// Which quantities on an ``ImportedRecipe`` were derived from a stated window
/// rather than published as a point. The window *is* the author's number, so the
/// obligation is the spec's: a consumer must never present a derived point as
/// the author's figure.
public struct DerivedQuantities: OptionSet, Sendable, Equatable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// ``ImportedRecipe/coffeeGrams`` is the midpoint of a stated dose window.
    public static let coffee = DerivedQuantities(rawValue: 1 << 0)
    /// ``ImportedRecipe/waterNominalGrams`` is a water window's midpoint — or, for a
    /// recipe stating a dose at a ratio, a windowed *dose*'s midpoint scaled by
    /// that ratio. Two stated points derive an exact water and set nothing here.
    public static let water = DerivedQuantities(rawValue: 1 << 1)
    /// ``ImportedRecipe/yieldGrams`` is the midpoint of a stated yield window.
    public static let yield = DerivedQuantities(rawValue: 1 << 2)
    /// ``ImportedRecipe/waterTemperatureCelsius`` is a temperature window's
    /// midpoint.
    public static let waterTemperature = DerivedQuantities(rawValue: 1 << 3)
    /// ``ImportedRecipe/pressureBar`` is a pressure window's midpoint.
    public static let pressure = DerivedQuantities(rawValue: 1 << 4)
    /// At least one step's water target, timed or not, is a `to_water` window's
    /// midpoint.
    public static let steps = DerivedQuantities(rawValue: 1 << 5)
    /// ``ImportedRecipe/ratio`` was computed from at least one midpointed
    /// operand, so the number is the codec's rather than a stated ratio. A
    /// stated `ratio` the windows bear out is the author's number and sets
    /// nothing here.
    public static let ratio = DerivedQuantities(rawValue: 1 << 6)
}

extension DerivedQuantities {
    /// Record that `quantity`'s single number is a stated window's midpoint — the
    /// plain rule, so the two places that do *not* follow it stay written out and
    /// stay visible as different.
    mutating func insert(_ member: DerivedQuantities, ifWindow quantity: Quantity?) {
        if quantity?.isWindow == true { insert(member) }
    }
}

extension ImportedRecipe {
    /// ``brewerLabel`` composed for a reader's language tag when it is drawn.
    /// A `nil` tag returns what ``brewerLabel`` holds.
    public func brewerLabel(forLanguage tag: String?) -> String? {
        brewer?.displayLabel(forLanguage: tag)
    }

    /// ``grindDescription`` composed for a reader's language tag when it is
    /// drawn. A `nil` tag returns what ``grindDescription`` holds.
    public func grindDescription(forLanguage tag: String?) -> String? {
        Grind(grinder: grinder, setting: grindSetting, micronsApprox: micronsApprox)
            .displayDescription(forLanguage: tag)
    }
}

/// One step of an imported recipe: a timed pour, or a step shown read-only.
public enum ImportedStep: Equatable, Hashable, Sendable {
    case pour(ImportedPourStep)
    case readOnly(ImportedReadOnlyStep)
}

extension ImportedRecipe {
    /// Every step of ``pourSteps`` and ``readOnlySteps``, in the order the
    /// document's author gave them. The format has a consumer keep that order,
    /// and neither list alone holds it: an untimed step between two pours has
    /// no time to be placed by.
    ///
    /// For a recipe built by hand, or one whose two lists were edited to
    /// another length since it was read, the order is not known: the pours
    /// come first, then the read-only steps.
    public var steps: [ImportedStep] {
        var pours = pourSteps.makeIterator()
        var shown = readOnlySteps.makeIterator()
        guard !stepIsPour.isEmpty, stepIsPour.count == pourSteps.count + readOnlySteps.count,
              stepIsPour.count(where: { $0 }) == pourSteps.count else {
            return pourSteps.map(ImportedStep.pour) + readOnlySteps.map(ImportedStep.readOnly)
        }
        return stepIsPour.compactMap {
            $0 ? pours.next().map(ImportedStep.pour) : shown.next().map(ImportedStep.readOnly)
        }
    }
}
