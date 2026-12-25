# Whole-suite test purge ledger

Baseline: `daf66e9` on `master`. Policy: [provider-eval-test-policy.md](provider-eval-test-policy.md),
whose protected boundaries applied to every file here. The
[provider and evaluation ledger](provider-eval-test-ledger.md) records the earlier pass.

Every registered test in the repository was classified keep, trim or delete: 509
registrations (an `it.each` counts once) across 38 files, Swift included. The result
was 456 keep, 50 trim and 3 delete. Review rejected all three deletes and two trims,
and repaired one trim's tests instead, all listed below. No test function was removed;
one `it.each` row was. About 66 assertions went, each for one of the reasons below.
Every Node and API file still passes with the same registrations, and all 78 iPad
unit tests and 18 UI tests pass on Xcode 26.4.1 with an iOS 26 iPad simulator.

## Tests that caught real mistakes in the last 30 days

No pull-request CI run failed between 24 November and 24 December 2026, and every
nightly failure was in the UI suite on unchanged code (see below). Two tests caught a
real bug in agent work during the window or just before it. Both are unchanged:

- `services/api/test/adminPage.test.mjs`, "refreshes class counts after minting without
  replacing unsaved model settings": failed on the old admin page, then drove the fix
  in `daf66e9`.
- `services/api/test/publicPlayer.test.ts`, "sends one report when the dialog is closed
  and reopened mid-send": fails on the player before `fa6fb46`.

## What was removed, by reason

**A removed feature is still gone.** The `guided-continue-keyboard` button (twice) and
the "Change answers" button in `TappletUITests.swift`; the "projectile" and "Earth
gravity" placeholders and the "format later" copy in `GuidedBriefTests.swift`; the old
"No Z in this word" message in `examples.test.mjs`. No source file produces any of them.

**Cannot fail.** Assertions that a string literal passed by value was not mutated
(`app.test.ts`, two); the lengths of the test's own fixtures (`app.test.ts`, four);
`not.toContain("AAAA")` on a lowercase hex digest (`auth.test.ts`); three negatives
implied by the positives above them (`assetOwnership.test.ts`); a class-code regex
on a statement that never receives the code (`class-access.test.mjs`); width, height
and length checks the fixture loader and digest already enforce
(`live-image-fixture.test.mjs`); a stub's own slug and URL compared with the same
literal (`TappletStoreTests.swift`, three).

**The framework, not our code.** `UIImage(data:)` decoding of a JPEG our code passed
through (`CameraImagePickerTests.swift`, `AppletPreviewSecurityTests.swift`);
`JSONEncoder` omitting nil optionals (`TappletAPIClientTests.swift`, two); the format
of `crypto.randomUUID()` (`imageSafety.test.ts`).

**Duplicates.** Each has a retained test with the same path, boundary and assertion:
the external-scheme loop after an exact set equality (`AppletPreviewSecurityTests.swift`);
the `Object.keys` check before a whole-object `toEqual`, the absent-field loop after an
exact key set, and a `thinking` check the schema validator rejects (`tkslopper.test.ts`);
the offline and malformed image-review blocks covered by the diagnostics rows
(`imageSafety.test.ts`); the `gpt-6-astra` row (same branch as `gpt-6-luna`), the
Muse Spark moderation block (same as the `muse-spark-1.3-contributor` row) and a
provider name asserted in `admin.test.ts` (`createProvider.test.ts`); a blank admin
origin that takes the unset-origin branch (`admin.test.ts`); a repeated identical read
(`d1Repository.test.ts`); two repeated reads (`repository.test.ts`); a hyphenated code row
that normalises to an existing row (`WorkshopAccessCodeTests.swift`); a throw caused by
`html: "bad"` rather than the metadata under test, and an external script hidden by an
unknown-key throw, still covered by the `assets/asset-one` row (`generation.test.ts`);
a saved-origin check that cleanup enforces (`publication-browser-fixture.test.mjs`);
`expect.any(String)` where exact summaries are asserted elsewhere (`app.test.ts`).

**Fixed sizes and copy pins.** Corpus and list sizes (`18 examples`, `4 examples`,
seven sliders, eight starter plans, two paragraphs), three placeholder strings, a
section title, the refine-suggestion id list (UI tests tap those ids) and the image
`quality: 85` tuning value. The bundled-example test now compares the loaded count
with the manifest, so a dropped seed still fails without pinning the corpus size.

## Repaired instead of removed

`modelCatalogue.test.ts` rows "html" and "size" sent invalid JSON, so they passed with
the content-type gate or the 256,000-byte bound removed. They now send a valid
catalogue as `text/html` and a valid catalogue padded past the bound; each fails
against its mutant.

## Rejected by review

- Deleting `testArtifactResponseDecodesHeadHTMLAndRevision` and
  `testRevisionDecodesOptionalTeacherComment`: those fields are optionals with
  synthesised `Codable`, so renaming the Swift property decodes `nil` silently. These
  tests are the only witnesses of the wire keys.
- Deleting "rejects publish batches that did not return both guarded writes": D1
  counts FTS trigger writes in `meta.changes`, and this mock is the only test that
  fails if `publish` is rewritten to trust that count.
- Removing the canonical-code network-limit rollback from `d1Repository.test.ts` and
  the activation results in `classInference.test.ts`: the remaining witness uses a
  legacy suffix code, and class codes are a protected boundary.
- Removing the `modelCatalogue.test.ts` rows (repaired instead, above).
- Removing the revised-source check from the advisory refinement test: the no-warning
  test cannot catch a refine path that returns early when a warning is present.
