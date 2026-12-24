import Foundation

/// A decoded CoffeeJSON document, each collection already validated and
/// normalized. Always-array: a single coffee, recipe or tasting is an array of
/// one.
public struct ImportedDocument: Equatable, Hashable, Sendable {
    public var beans: [ImportedBean]
    public var recipes: [ImportedRecipe]
    /// A document of tastings alone never reaches here — a tasting evaluates
    /// something, so `Codec` rejects it as empty.
    public var tastings: [ImportedTasting]
    /// The software that wrote this document. Informational: nothing here reads
    /// it, and a consumer must not change how it imports because of it.
    public var generator: Generator?
    /// The recipes of the document that this model could not hold, in document
    /// order. Each was left out of ``recipes``, and the rest of the document
    /// was read: tell the user that a recipe was left out.
    public var skippedRecipes: [SkippedRecipe]

    public init(
        beans: [ImportedBean] = [],
        recipes: [ImportedRecipe] = [],
        tastings: [ImportedTasting] = [],
        generator: Generator? = nil,
        skippedRecipes: [SkippedRecipe] = []
    ) {
        self.beans = beans
        self.recipes = recipes
        self.tastings = tastings
        self.generator = generator
        self.skippedRecipes = skippedRecipes
    }

    /// Co-location association: exactly one bean alongside ≥1 recipe means those
    /// recipes are *for* that bean (bag-to-brew). With several beans the link is
    /// ambiguous (the reserved `beans × recipes` cell), so this is `false` and a
    /// consumer imports the collections unlinked. The per-recipe answer —
    /// which also honors explicit references — is
    /// ``associatedBean(forRecipeAt:)``.
    public var recipesShareSingleBean: Bool { beans.count == 1 && !recipes.isEmpty }

    /// The bean a recipe is associated with, resolved by the spec's one rule
    /// (envelope § Association): an explicit `bean_ref` wins, matched against
    /// bean `id`s **byte-exactly** (case-sensitive); an unresolved reference —
    /// including one to a duplicated id, which makes the document malformed
    /// there — leaves the recipe associated with **no** bean, never an error
    /// and never a fallback to co-location. A recipe without a reference is
    /// associated with the single bean when exactly one is present
    /// (bag-to-brew), else with none.
    public func associatedBean(forRecipeAt index: Int) -> ImportedBean? {
        guard recipes.indices.contains(index) else { return nil }
        if let ref = recipes[index].beanRef { return beans.referenced(by: ref) }
        return beans.count == 1 ? beans[0] : nil
    }

    /// The recipe a tasting was brewed from: the one whose `id` matches its
    /// `recipe_ref` byte-exactly, or `nil`.
    ///
    /// There is **no positional fallback**. Co-location in this format triggers
    /// on a single *bean* and associates a coffee, so a tasting that names no
    /// recipe names none however few the document carries. An unresolved
    /// reference — including one to a duplicated id, which makes the document
    /// malformed there — leaves the tasting unlinked and is never an error. An
    /// id that one of ``skippedRecipes`` states counts too: the tasting may be
    /// of the recipe that was left out.
    public func associatedRecipe(forTastingAt index: Int) -> ImportedRecipe? {
        guard tastings.indices.contains(index), let ref = tastings[index].recipeRef,
              !skippedRecipes.contains(where: { $0.id?.utf8.elementsEqual(ref.utf8) == true })
        else { return nil }
        return recipes.referenced(by: ref)
    }

    /// The coffee a tasting was brewed with, resolved **independently** of the
    /// recipe it points at.
    ///
    /// The tasting's own `bean_ref` wins — including over the referenced
    /// recipe's, which is not a conflict but "I brewed your recipe with my
    /// coffee", the ordinary case for a recipe somebody else published.
    /// Answering with the recipe's bean there would name a coffee that was never
    /// in the cup. Absent a reference, a single co-located bean associates as it
    /// does for a recipe; with several, none does.
    public func associatedBean(forTastingAt index: Int) -> ImportedBean? {
        guard tastings.indices.contains(index) else { return nil }
        if let ref = tastings[index].beanRef { return beans.referenced(by: ref) }
        return beans.count == 1 ? beans[0] : nil
    }
}

/// A recipe that a document states and ``ImportedDocument/recipes`` leaves out,
/// because it lacks a quantity this model needs: its dose, its brew water or
/// ratio on a water basis, or its yield on a yield basis.
public struct SkippedRecipe: Equatable, Hashable, Sendable {
    /// Its place among the document's recipes, counting from 0. An element of
    /// `recipes` that is not an object is ignored and does not count.
    public let index: Int
    /// The recipe's own `id`, where it states one.
    public let id: String?
    /// Why it was left out.
    public let reason: ImportError

    public init(index: Int, id: String? = nil, reason: ImportError) {
        self.index = index
        self.id = id
        self.reason = reason
    }
}
