import Foundation

/// A validated, canonical-units tasting produced by `Codec.decodeDocument`.
///
/// Flat, like its siblings: the wire's nested `perceived` and `measured` objects
/// become named scalars. The nesting separates judgment from measurement, and
/// the member names keep that split.
public struct ImportedTasting: Equatable, Hashable, Sendable {
    /// Document-scoped identifier, verbatim as sent. A local label — and, as on
    /// ``ImportedBean``, deliberately not an `Identifiable` conformance: it is
    /// optional, it may repeat within one document, and it means nothing outside
    /// the document that carried it.
    public var id: String?
    /// The recipe reference as sent — resolve it with
    /// ``ImportedDocument/associatedRecipe(forTastingAt:)``.
    public var recipeRef: String?
    /// The coffee reference as sent — resolve it with
    /// ``ImportedDocument/associatedBean(forTastingAt:)``, which honors this
    /// over the referenced recipe's.
    public var beanRef: String?

    /// 1–5, as sent. Attributed opinion, never a property of the coffee.
    public var rating: Int?
    /// Perceived extraction, -1 (sour, under) … 0 (balanced) … 1 (bitter, over).
    /// A judgment — never render it as an extraction yield.
    public var perceivedExtraction: Double?
    /// Perceived strength, -1 (thin) … 0 (about right) … 1 (heavy).
    public var perceivedStrength: Double?
    /// What the drinker tasted, verbatim and in order, without a blank entry.
    /// Display text, not ids: two match after folding case and trimming
    /// surrounding whitespace, and by no looser rule.
    public var descriptors: [String]
    public var note: String?
    /// BCP-47 tag for ``note`` and ``descriptors``.
    public var lang: String?

    /// Total dissolved solids, percent by mass.
    public var tds: Double?
    /// The beverage mass actually weighed, canonical grams. A stated window
    /// contributes no point here, for the reason ``Quantity`` gives.
    public var measuredYieldGrams: Double?

    /// Extraction yield for this cup, as a percentage — **derived**, never sent.
    ///
    ///     extraction yield % = (beverage mass × TDS %) ÷ dose
    ///
    /// The format does not carry this number: storing it beside the measurements
    /// it comes from would hold one quantity in two places that can disagree. It
    /// states the arithmetic instead, and both reference implementations compute
    /// it, so two consumers get the same number.
    ///
    /// The beverage mass is this tasting's own measured yield when it carries one
    /// and the referenced recipe's yield otherwise — the measurement of this cup
    /// before the mass it was brewed against. A stated yield that gives no
    /// ``measuredYieldGrams`` derives nothing: a window, an unrecognized unit, a
    /// mass at or below 0, or a member of the wrong type. The cup was weighed, and
    /// the recipe's target is not what it weighed. The dose is that recipe's, so a
    /// tasting resolving no recipe derives nothing.
    ///
    /// `nil` whenever an input is missing or non-positive.
    public var extractionYieldPercent: Double?

    public init(
        id: String? = nil,
        recipeRef: String? = nil,
        beanRef: String? = nil,
        rating: Int? = nil,
        perceivedExtraction: Double? = nil,
        perceivedStrength: Double? = nil,
        descriptors: [String] = [],
        note: String? = nil,
        lang: String? = nil,
        tds: Double? = nil,
        measuredYieldGrams: Double? = nil,
        extractionYieldPercent: Double? = nil
    ) {
        self.id = id
        self.recipeRef = recipeRef
        self.beanRef = beanRef
        self.rating = rating
        self.perceivedExtraction = perceivedExtraction
        self.perceivedStrength = perceivedStrength
        self.descriptors = descriptors
        self.note = note
        self.lang = lang
        self.tds = tds
        self.measuredYieldGrams = measuredYieldGrams
        self.extractionYieldPercent = extractionYieldPercent
    }
}
