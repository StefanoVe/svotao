# Food category icons

Source: Material Design Icons by Pictogrammers (https://github.com/Templarian/MaterialDesign-SVG), Apache 2.0, see `LICENSE-MaterialDesignIcons`. Icons are unmodified, filled, 24x24 single-path SVG. Nothing was drawn for this project.

`mapping.json`:
- `yazio`: YAZIO `category` (only on `GET /products/{id}`, not in search hits) -> icon. 71 keys seen in a live crawl of ~410 products, plus 5 assumed (`eggs`, `nuts`, `honey`, `cake`, `sweets`).
- `off_food_groups`: Open Food Facts `food_groups_tags` (taxonomy `food_groups`) -> icon. Use the most specific tag present.
- `fallback`: `food-variant`, for no category, unknown keys, manual foods and label scans.

Weak matches (no good icon in the set): `spreads`, `spices`, `seafood` (no shrimp), `legumes`/`soyproducts` (sprout).
