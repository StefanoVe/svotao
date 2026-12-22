import NutritionCore

extension Food {
    var lastUsablePortion: LoggedPortion? {
        entries
            .sorted { $0.loggedAt > $1.loggedAt }
            .lazy
            .map { LoggedPortion(quantity: $0.quantity, unit: $0.unit, servingLabel: $0.servingLabel) }
            .first { $0.isUsable(in: servings) }
    }
}
