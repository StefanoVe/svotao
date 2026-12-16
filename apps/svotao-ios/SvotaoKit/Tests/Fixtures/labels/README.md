# Label corpus

Each label is a pair of files:

- `<id>.ocr.json`: an array of `OCRLine` (text, normalised box, confidence), dumped from the app's DEBUG OCR export (task T026).
- `<id>.expected.json`: the values a person reads off the photo, for example `{"basis":"per100g","per100":{"kcal":370,"fat":12.5},"servingGrams":30}`.

The fixtures in this folder are synthetic. They cover the layouts the parser handles: an Italian two-column table, English only, kJ only, a per-100 ml drink, "<0,5 g" and "tracce", decimal commas, values on separate OCR lines, a %RI column, a table with no header, and an inconsistent label.

Real labels are added by dumping the OCR JSON from the app's DEBUG export and writing the expected file by hand. The target is at least 50 real Italian and European labels (SC-001). `LabelParserCorpusTests` runs over every pair here and requires at least 90% of the expected values to match (tolerance: the larger of 0.05 and 1%).
