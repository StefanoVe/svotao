import Foundation
import NutritionCore

/// Result of reading one nutrition label. `per100` and `perServing` are set only when energy,
/// fat, carbs and protein were all found for that column.
public struct ParsedLabel: Sendable, Equatable {
    public var per100: Nutrients?
    public var perServing: Nutrients?
    public var servingGrams: Double?
    public var basis: Basis
    /// Values of the per-100 column.
    public var values: [NutrientKey: Double]
    /// Required (kcal, fat, carbs, protein) and optional (saturated fat, sugars, fibre, salt) fields not found.
    public var missing: Set<NutrientKey>
    /// Confidence (0–1) of each per-100 value: the OCR confidence, lowered for derived values.
    public var confidence: [NutrientKey: Double]
    /// True when kcal and 4·carbs + 4·protein + 9·fat + 2·fibre differ by more than 15%.
    public var consistencyWarning: Bool

    public init(
        per100: Nutrients?, perServing: Nutrients?, servingGrams: Double?, basis: Basis,
        values: [NutrientKey: Double], missing: Set<NutrientKey>,
        confidence: [NutrientKey: Double], consistencyWarning: Bool
    ) {
        self.per100 = per100
        self.perServing = perServing
        self.servingGrams = servingGrams
        self.basis = basis
        self.values = values
        self.missing = missing
        self.confidence = confidence
        self.consistencyWarning = consistencyWarning
    }
}

/// Rule-based reader of a nutrition facts table, from OCR lines. Pure Swift, no network, no model.
public enum LabelParser {
    public static func parse(_ lines: [OCRLine]) -> ParsedLabel {
        let rows: [[Cell]] = groupRows(lines).map { $0.map(Cell.init) }

        // Header: the rows above the first nutrient row that carry column markers.
        var header: [HeaderColumn] = []
        var headerRows = Set<Int>()
        for (index, cells) in rows.enumerated() {
            if NutrientSynonyms.target(for: rowLabel(cells)) != nil { break }
            let columns = cells.flatMap(headerColumns)
            if !columns.isEmpty {
                header += columns
                headerRows.insert(index)
            }
        }

        var found: [Column: [NutrientKey: Double]] = [:]
        var confidence: [Column: [NutrientKey: Double]] = [:]
        var energyWithoutValues = false

        for (index, cells) in rows.enumerated() where !headerRows.contains(index) {
            var items: [Item] = []
            for (cellIndex, cell) in cells.enumerated() {
                for number in cell.numbers where number.unit != "%" {
                    items.append(Item(
                        value: number.value, unit: number.unit, cell: cellIndex,
                        x: cell.x, confidence: cell.line.confidence))
                }
            }

            let label = rowLabel(cells)
            var rowTarget = NutrientSynonyms.target(for: label)
            // Energy split over two rows: "Energia" alone, then "370 kcal" on the next row.
            if rowTarget == nil, energyWithoutValues, !items.isEmpty { rowTarget = .energy }
            energyWithoutValues = rowTarget == .energy && items.isEmpty
            guard let rowTarget, !items.isEmpty else { continue }

            switch rowTarget {
            case .nutrient(let key):
                let oneCell = Set(items.map(\.cell)).count == 1
                let orderOnly = header.isEmpty || (oneCell && items.count >= 2)
                for (i, item) in items.enumerated() {
                    let column = column(index: i, x: item.x, orderOnly: orderOnly, header: header)
                    record(&found, &confidence, column, key, item.value, item.confidence)
                }

            case .energy:
                let groups = energyGroups(items, nameUnits: energyUnits(of: label))
                let oneCell = Set(groups.map(\.cell)).count == 1
                let orderOnly = header.isEmpty || (oneCell && groups.count >= 2)
                for (i, group) in groups.enumerated() {
                    let column = column(index: i, x: group.x, orderOnly: orderOnly, header: header)
                    if let kcal = group.kcal {
                        record(&found, &confidence, column, .kcal, kcal, group.confidence)
                    } else if let kj = group.kj {
                        record(&found, &confidence, column, .kcal,
                               Nutrients.kcal(fromKJ: kj), group.confidence * 0.8)
                    }
                    if let kj = group.kj {
                        record(&found, &confidence, column, .kj, kj, group.confidence)
                    }
                }
            }
        }

        let per100Values = found[.per100] ?? [:]
        let servingValues = found[.serving] ?? [:]
        let per100 = nutrients(from: per100Values)
        let perServing = nutrients(from: servingValues)

        let required: [NutrientKey] = [.kcal, .fat, .carbs, .protein]
        let optional: [NutrientKey] = [.saturatedFat, .sugars, .fiber, .salt]
        let missing = Set((required + optional).filter { per100Values[$0] == nil })

        let basisIsMl = header.contains { $0.column == .per100 && $0.ml }
        let servingGrams = header.first(where: { $0.column == .serving })?.grams

        return ParsedLabel(
            per100: per100,
            perServing: perServing,
            servingGrams: servingGrams,
            basis: basisIsMl ? .per100ml : .per100g,
            values: per100Values,
            missing: missing,
            confidence: confidence[.per100] ?? [:],
            consistencyWarning: (per100 ?? perServing).map(isInconsistent) ?? false)
    }

    // MARK: - Rows

    /// Groups lines whose vertical centres lie within about half a line height of each other.
    private static func groupRows(_ lines: [OCRLine]) -> [[OCRLine]] {
        guard !lines.isEmpty else { return [] }
        let heights = lines.map(\.box.height).sorted()
        let tolerance = max(heights[heights.count / 2] * 0.5, 0.001)

        var rows: [[OCRLine]] = []
        var anchor = 0.0
        for line in lines.sorted(by: { $0.box.midY < $1.box.midY }) {
            if !rows.isEmpty, abs(line.box.midY - anchor) <= tolerance {
                let count = Double(rows[rows.count - 1].count)
                anchor = (anchor * count + line.box.midY) / (count + 1)
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
                anchor = line.box.midY
            }
        }
        return rows.map { $0.sorted { $0.box.x < $1.box.x } }
    }

    private static func rowLabel(_ cells: [Cell]) -> String {
        cells.map(\.label).joined(separator: " ")
    }

    // MARK: - Header

    private static let servingWords = ["porzione", "porzioni", "serving", "portion"]

    /// Column markers in one OCR line: "per 100 g", "100 ml", "porzione (30 g)".
    private static func headerColumns(_ cell: Cell) -> [HeaderColumn] {
        let text = foldText(cell.line.text)
        let has100 = cell.numbers.contains {
            $0.value == 100 && ($0.unit == nil || $0.unit == "g" || $0.unit == "ml")
        }
        let isServing = servingWords.contains { containsWord(text, $0) }
        guard has100 || isServing else { return [] }

        let ml = cell.numbers.contains { $0.value == 100 && $0.unit == "ml" }
        let grams = cell.numbers.first(where: {
            $0.value != 100 && ($0.unit == "g" || $0.unit == "ml")
        })?.value
        let box = cell.line.box

        if has100 && isServing {
            // Both markers in one line: the per-100 column is on the left, the serving one on the right.
            return [
                HeaderColumn(column: .per100, x: box.x + box.width * 0.25, ml: ml, grams: nil),
                HeaderColumn(column: .serving, x: box.x + box.width * 0.75, ml: false, grams: grams),
            ]
        }
        if has100 {
            return [HeaderColumn(column: .per100, x: cell.x, ml: ml, grams: nil)]
        }
        return [HeaderColumn(column: .serving, x: cell.x, ml: false, grams: grams)]
    }

    /// Column for a value. Uses the order of values when they share one line or when there is no
    /// header; otherwise the nearest header column.
    private static func column(
        index: Int, x: Double, orderOnly: Bool, header: [HeaderColumn]
    ) -> Column {
        if orderOnly { return index == 0 ? .per100 : .serving }
        return header.min(by: { abs($0.x - x) < abs($1.x - x) })?.column ?? .per100
    }

    // MARK: - Energy

    /// Units named in the row label, e.g. "Energia kJ/kcal". Unitless numbers take them in order.
    private static func energyUnits(of label: String) -> [String] {
        let hasKJ = containsWord(label, "kj")
        let hasKcal = containsWord(label, "kcal")
        if hasKJ && hasKcal { return ["kj", "kcal"] }
        if hasKJ { return ["kj"] }
        return hasKcal ? ["kcal"] : []
    }

    /// Pairs kJ and kcal values into one group per column ("1550 kJ / 370 kcal").
    private static func energyGroups(_ items: [Item], nameUnits: [String]) -> [EnergyGroup] {
        var groups: [EnergyGroup] = []
        var unitless = 0
        for item in items {
            let unit: String
            if let known = item.unit {
                unit = known
            } else {
                unit = nameUnits.isEmpty ? "kcal" : nameUnits[unitless % nameUnits.count]
                unitless += 1
            }
            guard unit == "kj" || unit == "kcal" else { continue }

            let alreadySet = unit == "kj" ? groups.last?.kj != nil : groups.last?.kcal != nil
            if groups.isEmpty || alreadySet {
                groups.append(EnergyGroup(cell: item.cell, x: item.x, confidence: item.confidence))
            }
            if unit == "kj" {
                groups[groups.count - 1].kj = item.value
            } else {
                groups[groups.count - 1].kcal = item.value
            }
        }
        return groups
    }

    // MARK: - Values

    private static func record(
        _ found: inout [Column: [NutrientKey: Double]],
        _ confidence: inout [Column: [NutrientKey: Double]],
        _ column: Column, _ key: NutrientKey, _ value: Double, _ itemConfidence: Double
    ) {
        if found[column]?[key] != nil { return }
        found[column, default: [:]][key] = value
        confidence[column, default: [:]][key] = itemConfidence
    }

    private static func nutrients(from v: [NutrientKey: Double]) -> Nutrients? {
        guard let kcal = v[.kcal], let fat = v[.fat], let carbs = v[.carbs], let protein = v[.protein]
        else { return nil }
        return Nutrients(
            kcal: kcal, kj: v[.kj], fat: fat, saturatedFat: v[.saturatedFat], carbs: carbs,
            sugars: v[.sugars], fiber: v[.fiber], protein: protein, salt: v[.salt])
    }

    /// kcal against 4·carbs + 4·protein + 9·fat + 2·fibre, flagged beyond 15%.
    private static func isInconsistent(_ n: Nutrients) -> Bool {
        guard n.kcal > 0 else { return false }
        let computed = 4 * n.carbs + 4 * n.protein + 9 * n.fat + 2 * (n.fiber ?? 0)
        return abs(n.kcal - computed) / n.kcal > 0.15
    }
}

// MARK: - Private model

private enum Column: Sendable {
    case per100, serving
}

private struct HeaderColumn {
    let column: Column
    let x: Double
    let ml: Bool
    let grams: Double?
}

private struct Item {
    let value: Double
    let unit: String?
    let cell: Int
    let x: Double
    let confidence: Double
}

private struct EnergyGroup {
    var kcal: Double?
    var kj: Double?
    let cell: Int
    let x: Double
    let confidence: Double

    init(cell: Int, x: Double, confidence: Double) {
        self.cell = cell
        self.x = x
        self.confidence = confidence
    }
}

private struct RawNumber {
    let value: Double
    let unit: String?
}

/// One OCR line after scanning: its folded name without numbers, and the numbers in it.
private struct Cell {
    let line: OCRLine
    let label: String
    let numbers: [RawNumber]

    init(_ line: OCRLine) {
        self.line = line
        let scanned = Scanner.scan(line.text)
        self.label = scanned.label
        self.numbers = scanned.numbers
    }

    var x: Double { line.box.midX }
}

private func isDigit(_ c: Character) -> Bool { c >= "0" && c <= "9" }

private func hasWord(_ chars: [Character], _ i: Int, _ word: String) -> Bool {
    let w = Array(word)
    let end = i + w.count
    guard end <= chars.count, Array(chars[i..<end]) == w else { return false }
    return end == chars.count || !chars[end].isLetter
}

/// Hand-written scanner for "12,5 g", "<0,5 g", "tracce", "1.550 kJ", "18 %".
private enum Scanner {
    static let units: Set<String> = ["kj", "kcal", "g", "mg", "mcg", "µg", "ml", "kg", "l"]
    static let traceWords = ["tracce", "trace"]

    static func scan(_ text: String) -> (label: String, numbers: [RawNumber]) {
        let chars = Array(foldText(text))
        let n = chars.count
        var label = ""
        var numbers: [RawNumber] = []
        var i = 0

        func startsToken(_ k: Int) -> Bool {
            k == 0 || !(chars[k - 1].isLetter || isDigit(chars[k - 1]))
        }

        while i < n {
            if startsToken(i), let word = traceWords.first(where: { hasWord(chars, i, $0) }) {
                numbers.append(RawNumber(value: 0, unit: nil))
                label.append(" ")
                i += word.count
                continue
            }

            var j = i
            var bound = false
            if chars[j] == "<" {
                bound = true
                j += 1
                while j < n && chars[j] == " " { j += 1 }
            }
            guard startsToken(i), j < n, isDigit(chars[j]) else {
                label.append(chars[i])
                i += 1
                continue
            }

            var intPart = ""
            while j < n && isDigit(chars[j]) {
                intPart.append(chars[j])
                j += 1
            }
            var fracPart = ""
            var hasSeparator = false
            if j + 1 < n, chars[j] == "," || chars[j] == ".", isDigit(chars[j + 1]) {
                hasSeparator = true
                j += 1
                while j < n && isDigit(chars[j]) {
                    fracPart.append(chars[j])
                    j += 1
                }
            }

            var k = j
            while k < n && chars[k] == " " { k += 1 }
            var unit: String? = nil
            if k < n && chars[k] == "%" {
                unit = "%"
                k += 1
            } else {
                var letters = ""
                var m = k
                while m < n && chars[m].isLetter {
                    letters.append(chars[m])
                    m += 1
                }
                if units.contains(letters) {
                    unit = letters
                    k = m
                }
            }

            var value: Double
            if hasSeparator && fracPart.count == 3 && intPart != "0"
                && (unit == "kj" || unit == "kcal") {
                // Thousands separator: "1.550 kJ" or "1,550 kcal".
                value = Double(intPart + fracPart) ?? 0
            } else if hasSeparator {
                value = Double(intPart + "." + fracPart) ?? 0
            } else {
                value = Double(intPart) ?? 0
            }
            if bound { value = 0 } // "<0,5 g" is an upper bound, read as 0.

            numbers.append(RawNumber(value: value, unit: unit))
            label.append(" ")
            i = k
        }
        return (label, numbers)
    }
}
