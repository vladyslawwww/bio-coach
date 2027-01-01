# SpindleVision package rules

- Reads barcodes and printed labels on this device. Never send an image anywhere or write one to disk.
- Parsers return `nil` when the label is unclear. A wrong dose is worse than an empty field.
- Keep parsers pure: they take recognised text, not images, so tests need no camera or Vision model.
- The package knows nothing about supplements, food or machines in the app. Callers map its results to their own types.
- Fixtures are synthetic. Never commit a photo of a real label or anything from a user's export.
