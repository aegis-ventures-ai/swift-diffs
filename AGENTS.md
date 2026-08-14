# Swift Diffs contributor guidance

- `docs/GOAL.md` is the product authority, `docs/SPEC.md` is the implementation authority, and `docs/VALIDATION.md` is the validation contract.
- Keep the package native-only: no WebKit, HTML, JavaScript, network access, persistence, or third-party runtime dependencies.
- Keep input, preparation, and presentation value types independent of AppKit and SwiftUI. AppKit text storage and layout belong in the renderer boundary.
- Preserve strict Swift concurrency. Workers return immutable values; platform text objects stay on the main actor.
- Use deterministic fixtures and semantic assertions. Do not make tests depend on private storage, colors, or incidental TextKit layout details.
- Do not claim performance or release readiness until the rendering prototype has produced a checked-in `docs/PERFORMANCE.md` baseline.

Run `Scripts/check-setup.sh` for the current bootstrap checks. Product implementation
and the complete validation runbook begin only after the prototype decisions are
recorded.
