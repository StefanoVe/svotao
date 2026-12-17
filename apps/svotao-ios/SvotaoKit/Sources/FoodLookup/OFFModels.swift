import Foundation
import NutritionCore

/// Which catalogue a product was read from.
public enum ProductSource: String, Sendable, Codable {
    case openFoodFacts, yazio
}

/// A product read from Open Food Facts or YAZIO, already mapped to Svotao's nutrition model.
/// Nutrition values are per 100 g or per 100 ml (`basis`).
public struct RemoteProduct: Sendable, Equatable {
    /// Scanned or known barcode. `""` for a YAZIO product that was not found by barcode.
    public let barcode: String
    public let name: String
    public let brand: String?
    public let quantity: String?
    public let servingSize: String?
    public let servingGrams: Double?
    public let basis: Basis
    public let nutrients: Nutrients
    /// Required values (kcal, fat, carbs, protein) that the source did not provide. They are 0 in `nutrients`.
    public let missingFields: Set<NutrientKey>
    public let source: ProductSource
    /// Another source that confirmed the same product, when known.
    public let secondarySource: ProductSource?
    /// The id in `source` (OFF: the barcode; YAZIO: `product_id`).
    public let sourceProductId: String?
    /// Named servings (`Serving.label`, `Serving.grams`), in base units.
    public let servings: [Serving]
    /// Nutrients on which the sources disagree. Filled by the merge step, empty for a single source.
    public let conflicts: Set<NutrientKey>
    /// EAN codes the source lists for this product (YAZIO detail `eans`). Empty when unknown.
    public let eans: [String]
    /// Icon name from `FoodCategoryIcon` (YAZIO category or OFF food groups). nil when no category is mapped.
    public let categoryKey: String?

    public init(
        barcode: String, name: String, brand: String?, quantity: String?, servingSize: String?,
        servingGrams: Double?, basis: Basis, nutrients: Nutrients, missingFields: Set<NutrientKey>,
        source: ProductSource = .openFoodFacts, secondarySource: ProductSource? = nil,
        sourceProductId: String? = nil, servings: [Serving] = [], conflicts: Set<NutrientKey> = [],
        eans: [String] = [], categoryKey: String? = nil
    ) {
        self.barcode = barcode
        self.name = name
        self.brand = brand
        self.quantity = quantity
        self.servingSize = servingSize
        self.servingGrams = servingGrams
        self.basis = basis
        self.nutrients = nutrients
        self.missingFields = missingFields
        self.source = source
        self.secondarySource = secondarySource
        self.sourceProductId = sourceProductId
        self.servings = servings
        self.conflicts = conflicts
        self.eans = eans
        self.categoryKey = categoryKey
    }
}

/// One page of text-search results.
public struct RemoteSearchPage: Sendable, Equatable {
    public let items: [RemoteProduct]
    public let page: Int
    public let pageCount: Int
    public let totalCount: Int

    public init(items: [RemoteProduct], page: Int, pageCount: Int, totalCount: Int) {
        self.items = items
        self.page = page
        self.pageCount = pageCount
        self.totalCount = totalCount
    }
}

// MARK: - Wire format

/// A number that OFF sends either as a JSON number or as a string ("56", "1,5"). Never throws.
struct LooseDouble: Decodable, Sendable, Equatable {
    let value: Double?

    init(from decoder: any Decoder) throws {
        let container = try? decoder.singleValueContainer()
        if let number = (try? container?.decode(Double.self)) ?? nil, number.isFinite {
            value = number
        } else if let text = (try? container?.decode(String.self)) ?? nil {
            let normalized = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            value = Double(normalized).flatMap { $0.isFinite ? $0 : nil }
        } else {
            value = nil
        }
    }
}

/// Decodes an array element by element, skipping elements that do not decode.
struct LossyArray<Element: Decodable & Sendable>: Decodable, Sendable {
    let elements: [Element]

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var result: [Element] = []
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                result.append(element)
            } else {
                _ = try? container.decode(DiscardedValue.self)
            }
        }
        elements = result
    }
}

private struct DiscardedValue: Decodable {
    init(from decoder: any Decoder) throws {}
}

/// `nutrition.aggregated_set.nutrients.<key>` in the v3 product response.
private struct AggregatedNutrient: Decodable, Sendable {
    let value: Double?

    private enum CodingKeys: String, CodingKey { case value }

    init(from decoder: any Decoder) throws {
        let container = try? decoder.container(keyedBy: CodingKeys.self)
        let loose = (try? container?.decodeIfPresent(LooseDouble.self, forKey: .value)) ?? nil
        value = loose?.value
    }
}

private struct AggregatedNutrition: Decodable, Sendable {
    let nutrients: [String: Double]

    private enum CodingKeys: String, CodingKey { case aggregatedSet = "aggregated_set" }
    private enum SetKeys: String, CodingKey { case nutrients }

    init(from decoder: any Decoder) throws {
        let root = try? decoder.container(keyedBy: CodingKeys.self)
        let set = (try? root?.nestedContainer(keyedBy: SetKeys.self, forKey: .aggregatedSet))
        let entries = (try? set?.decodeIfPresent([String: AggregatedNutrient].self, forKey: .nutrients)) ?? nil
        nutrients = (entries ?? [:]).compactMapValues { $0.value }
    }
}

/// One product object as OFF returns it (v3 product endpoint, v3 search hits, legacy `products` entries).
/// Every field is optional so that a missing or oddly typed field never fails the whole product.
struct OFFProduct: Decodable, Sendable {
    let code: String?
    let productName: String?
    let productNameIT: String?
    let brand: String?
    let quantity: String?
    let servingSize: String?
    let servingQuantity: Double?
    let nutritionDataPer: String?
    /// Flat per-100 keys such as `fat_100g`. Empty in the v3 product endpoint; filled in search hits.
    let nutriments: [String: Double]
    /// Per-100 values keyed by base name such as `fat`, from `nutrition.aggregated_set`. Filled in v3 products.
    let aggregated: [String: Double]
    /// `food_groups_tags`, e.g. `en:fruits`. nil when missing.
    let foodGroupsTags: [String]?

    private enum CodingKeys: String, CodingKey {
        case code, brands, quantity, nutriments, nutrition
        case foodGroupsTags = "food_groups_tags"
        case productName = "product_name"
        case productNameIT = "product_name_it"
        case servingSize = "serving_size"
        case servingQuantity = "serving_quantity"
        case nutritionDataPer = "nutrition_data_per"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = OFFProduct.text(c, .code)
        productName = OFFProduct.text(c, .productName)
        productNameIT = OFFProduct.text(c, .productNameIT)
        quantity = OFFProduct.text(c, .quantity)
        servingSize = OFFProduct.text(c, .servingSize)
        nutritionDataPer = OFFProduct.text(c, .nutritionDataPer)
        servingQuantity = ((try? c.decodeIfPresent(LooseDouble.self, forKey: .servingQuantity)) ?? nil)?.value
        brand = OFFProduct.firstBrand(c)
        nutriments = ((try? c.decodeIfPresent([String: LooseDouble].self, forKey: .nutriments)) ?? nil)?
            .compactMapValues { $0.value } ?? [:]
        aggregated = ((try? c.decodeIfPresent(AggregatedNutrition.self, forKey: .nutrition)) ?? nil)?
            .nutrients ?? [:]
        foodGroupsTags = (try? c.decodeIfPresent([String].self, forKey: .foodGroupsTags)) ?? nil
    }

    /// A string field, or nil when it is missing, null, not a string or blank.
    private static func text(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> String? {
        guard let raw = (try? c.decodeIfPresent(String.self, forKey: key)) ?? nil else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// `brands` is a comma-separated string in the product endpoint and an array of `xx:name` tags in search.
    private static func firstBrand(_ c: KeyedDecodingContainer<CodingKeys>) -> String? {
        let candidates: [String]
        if let list = (try? c.decodeIfPresent([String].self, forKey: .brands)) ?? nil {
            candidates = list
        } else if let joined = (try? c.decodeIfPresent(String.self, forKey: .brands)) ?? nil {
            candidates = joined.components(separatedBy: ",")
        } else {
            candidates = []
        }
        for candidate in candidates {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            let stripped = stripLanguagePrefix(trimmed)
            if !stripped.isEmpty { return stripped }
        }
        return nil
    }

    /// Removes a leading `xx:` language tag, as in `xx:mamma-gulotta-s`.
    private static func stripLanguagePrefix(_ value: String) -> String {
        guard let colon = value.firstIndex(of: ":"),
              value.distance(from: value.startIndex, to: colon) == 2
        else { return value }
        return String(value[value.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
    }

    /// Per-100 value for a base name such as `fat` or `energy-kcal`, from the flat keys or the aggregated set.
    func per100(_ base: String) -> Double? {
        nutriments["\(base)_100g"] ?? aggregated[base]
    }

    /// Maps to a `RemoteProduct`. `fallbackBarcode` is used when the response has no `code`.
    func remoteProduct(fallbackBarcode: String) -> RemoteProduct {
        let kcal = per100("energy-kcal") ?? per100("energy-kj").map { Nutrients.kcal(fromKJ: $0) }
        let fat = per100("fat")
        let carbs = per100("carbohydrates")
        let protein = per100("proteins")

        var missing: Set<NutrientKey> = []
        if kcal == nil { missing.insert(.kcal) }
        if fat == nil { missing.insert(.fat) }
        if carbs == nil { missing.insert(.carbs) }
        if protein == nil { missing.insert(.protein) }

        let nutrients = Nutrients(
            kcal: kcal ?? 0,
            kj: per100("energy-kj"),
            fat: fat ?? 0,
            saturatedFat: per100("saturated-fat"),
            carbs: carbs ?? 0,
            sugars: per100("sugars"),
            fiber: per100("fiber"),
            protein: protein ?? 0,
            salt: per100("salt"))

        let name = productNameIT ?? productName ?? code ?? fallbackBarcode
        let barcode = code ?? fallbackBarcode
        return RemoteProduct(
            barcode: barcode,
            name: name,
            brand: brand,
            quantity: quantity,
            servingSize: servingSize,
            servingGrams: servingQuantity.flatMap { $0 > 0 ? $0 : nil },
            basis: OFFProduct.basis(nutritionDataPer: nutritionDataPer, quantity: quantity),
            nutrients: nutrients,
            missingFields: missing,
            source: .openFoodFacts,
            sourceProductId: barcode,
            categoryKey: FoodCategoryIcon.resolvedKey(yazio: nil, offGroups: foodGroupsTags))
    }

    /// `per100ml` when `nutrition_data_per` or `quantity` names a liquid unit (ml, cl, l), otherwise `per100g`.
    static func basis(nutritionDataPer: String?, quantity: String?) -> Basis {
        if let per = nutritionDataPer?.lowercased(), per.contains("ml") { return .per100ml }
        if let quantity, quantity.lowercased().firstMatch(of: /\d[\d.,]*\s*(ml|cl|l)\b/) != nil {
            return .per100ml
        }
        return .per100g
    }
}

/// Response of `GET /api/v3.6/product/{barcode}`. A missing `product` means not found.
struct OFFProductResponse: Decodable, Sendable {
    let status: String?
    let product: OFFProduct?

    private enum CodingKeys: String, CodingKey { case status, product }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? nil
        product = (try? c.decodeIfPresent(OFFProduct.self, forKey: .product)) ?? nil
    }

    /// The mapped product, or nil when OFF reports it as not found.
    func found(barcode: String) -> RemoteProduct? {
        guard let product, status != "failure" else { return nil }
        return product.remoteProduct(fallbackBarcode: barcode)
    }
}

/// Response of search-a-licious (`hits`) or of the legacy `cgi/search.pl` (`products`).
struct OFFSearchResponse: Decodable, Sendable {
    let products: [OFFProduct]
    let count: Int?
    let page: Int?
    let pageCount: Int?

    private enum CodingKeys: String, CodingKey {
        case hits, products, count, page
        case pageCount = "page_count"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let hits = ((try? c.decodeIfPresent(LossyArray<OFFProduct>.self, forKey: .hits)) ?? nil)?.elements
        let legacy = ((try? c.decodeIfPresent(LossyArray<OFFProduct>.self, forKey: .products)) ?? nil)?.elements
        products = hits ?? legacy ?? []
        count = OFFSearchResponse.int(c, .count)
        page = OFFSearchResponse.int(c, .page)
        pageCount = OFFSearchResponse.int(c, .pageCount)
    }

    private static func int(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Int? {
        guard let value = ((try? c.decodeIfPresent(LooseDouble.self, forKey: key)) ?? nil)?.value else {
            return nil
        }
        return Int(value.rounded())
    }

    /// Maps to a page. Products without a barcode are skipped. `requestedPage` fills a missing `page`.
    func page(requestedPage: Int) -> RemoteSearchPage {
        let items = products.compactMap { product -> RemoteProduct? in
            guard product.code != nil else { return nil }
            return product.remoteProduct(fallbackBarcode: "")
        }
        return RemoteSearchPage(
            items: items,
            page: page ?? requestedPage,
            pageCount: max(pageCount ?? 1, 1),
            totalCount: count ?? items.count)
    }
}
