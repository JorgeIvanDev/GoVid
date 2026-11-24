# Working on GoVid (powered by CNIDARIA)

GoVid is the native iOS phone-toss prototype. The toss is CNIDARIA's original organism.

## Order of authority

1. **[`docs/CNIDARIA-CONSTITUTION.md`](docs/CNIDARIA-CONSTITUTION.md)**: the founder's vision. It overrides this file, generic best practice and any automation prompt.
2. This file.
3. The main project's `AGENTS.md` in `JorgeIvanDev/-sky-rsvp`, for shared rules and current product state.

**Session protocol:** the canonical project documents live in `JorgeIvanDev/-sky-rsvp/docs/`:
`FOUNDER_VISION.md`, `PROJECT_HISTORY.md`, `KNOWN_REGRESSIONS.md`, `VERIFIED_FEATURES.md`, `ROADMAP.md` and `RELEASE_GATES.md`.
Consult them at the start of every session and update them with anything learned here. Never sacrifice previously verified functionality to introduce new functionality.

The founder owns creative direction (names, artwork, tone, scoring rules). Engineering owns reliability, security, privacy, testing and implementation. If a change needs a product decision, propose it; do not ship it. When uncertain, preserve the original experience and simplify the implementation.

## What the constitution means here

- **Reversible logo:** `LogoFlipKit.swift` flips `CnidariaLogo` top ↔ bottom on the X axis. That transformation and duality are identity. Keep the asset and the flip.
- **Detection** (`CnidariaTossApp.swift`): must be reliable and fail closed. Ambiguous impacts are not catches.
- **Scoring:** must be understandable and credible, and must encourage skill and controlled, safe movement rather than reckless height or dangerous throws.
- **Evidence:** Core Motion readings are self-reported sensor evidence, not a verified physical catch. Say so in UI and in any data sent off-device.
- **Privacy:** no location, analytics or tracking SDKs without founder approval. Motion traces stay on-device unless the player explicitly shares them.
- **Economics:** wallets/CNT never gate play.

## Open founder decision (do not resolve unilaterally)

`score = 30*height + 12*spinRevs + 8*(catchQuality/10) - 6*drift`, with height capped at 20 m. Height dominates, and catch quality is worth at most 8 points. This conflicts with "skill and controlled, safe movement rather than reckless height". The founder must choose the new weighting before anyone changes it.

## Verification

Core Motion needs a physical iPhone; the simulator cannot detect tosses. Report changes as **verified on device**, **builds only** or **unverified**. Never claim a toss was verified from code alone.
