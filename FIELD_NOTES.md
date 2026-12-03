# PhotoScan physical testing follow-ups

Session: 2026-11-30. These are user-reported observations and proposed improvements, not confirmed root causes or completed fixes.

## Resolved setup issue: polarizing-sheet protective film

One side of a light's polarizing sheet still had its protective film attached; the user had removed only the other side. Removing the remaining film resolved the major glare/rainbow problem, and the setup is now working reasonably well. Earlier speculation that the print's own coating made cross polarization unsuitable was premature. If setup guidance is added, explicitly mention checking both sides for removable protective film.

## Open follow-ups

### 1. Automatic crop reliability

- Automatic print boundary detection failed on approximately 20% of captures during this session.
- The user suspects rotated prints may be more likely to fail; this is unconfirmed.
- Investigate with real captures at several rotations, including examples that currently fail, and inspect detection versus manual corner placement.

### 2. Gray-balance dialog responsiveness

Implementation follow-up (2026-12-03): the chart now gets a cached, orientation-correct 1,600-pixel preview decoded off the main thread before presentation. The original bytes remain the calibration source. Synthetic preview and gray-balance checks pass. In a standalone dialog using a generated 48-megapixel chart, target switching and rectangle selection both worked; the cause of the reported slowdown and physical full-resolution interaction still need validation.

- The gray-balance dialog is very sluggish. The 12% / 18% target dropdown can take many seconds to react and is effectively unusable.
- Inspection found full-resolution `NSImage(data:)` creation inside `GrayChartView`'s view body. Repeated image creation/decoding/drawing is a candidate cause, not a profiled diagnosis.
- Investigate main-thread work and prepare/cache a display-sized preview if appropriate, retaining the original capture for calibration measurements.
- Verify dropdown interaction and dragging the sample rectangle on a physical full-resolution capture.

### 3. Capture-first workflow and guided calibration

Implementation follow-up (2026-12-03): Capture opens a resumable guide at the exact missing prerequisite. Light matching, gray balance, and flat field are required by default; Scan without Calibration is an explicit, launch-only testing mode and applies no corrections. The guide shows completed steps, explicit patch-selection instructions, and a final Capture Photo action after reference removal. Readiness/preview smoke checks and the desktop build pass; physical workflow testing remains pending.

- The overall calibration process is confusing. The user wants to scan photos but cannot easily tell what is required to enable Capture.
- Make Capture the prominent primary action instead of presenting calibration controls as the main workflow.
- When calibration is required, walk the user through the necessary steps from Capture rather than requiring them to discover which buttons to press.
- Explain the exact remaining prerequisite. During this session, gray balance was saved but the status still requested both gray balance and flat field, while Capture remained disabled.
- Make manual gray-patch selection explicit; the dialog initially appeared stuck because it did not clearly instruct the user to drag a rectangle.

### 4. Flat-field instructions and visual feedback

- Explain what must fill the camera view before Capture Flat Field: a uniform, flat, matte neutral reference covering the full capture area, under the final lighting and locked camera setup.
- Show what is being captured so the user can judge framing and suitability.
- Consider a before/after comparison showing the reference image without and with flat-field correction, plus spatial-uniformity diagnostics.
- Keep color matching on a small neutral patch distinct from evaluating lighting across the full scan area. A valid small patch does not establish even full-area coverage.

### 5. Default capture orientation

- Provide a way to set the default camera/output orientation so the user does not have to rotate every captured image manually.
- Decide how the preference should apply to previews, crop review, and finished outputs, and how it should persist between captures/sessions.

### 6. Archive and project usability

Implementation follow-up (2026-12-03): named folder-backed projects now have a thumbnail browser, automatic capture-session grouping, search/filter/sort, reopening of unfinished reviews after restart, batch metadata/rotation, and selected/project flat-folder exports. Export date filling is explicit and preserves recorded date knowledge plus a generated description note; export history distinguishes later edits. Browser/model/export smoke checks and the desktop build pass; native preview checks cover browser selection and editing/export dialogs. Physical collection workflow testing remains pending. Folder chooser presentation is now asynchronous with diagnostic events; the originally reported spinner/delay is not a confirmed resolved issue.

- The archive's machine-generated directory names and deeply nested image files are difficult to navigate as a user.
- Consider a project concept and a friendly browser of captured images, separate from the internal datastore layout.
- Let users find, review, and export scans without understanding internal asset directories.
- An additional observation during this session: Archive Folder sometimes appeared unresponsive or briefly showed a spinner, although Logs responded immediately. The folder was already selected; the cause of the chooser behavior is unconfirmed.
- Selecting the same archive folder now preserves calibration references (2026-12-03); changing folders still clears gray balance and flat field.

### 7. Guided polarizer setup and live feedback

- Lead the user through polarizer setup as part of calibration so the step is not forgotten.
- Explicitly ask the user to rotate the camera polarizer until glare is maximally reduced, with a live preview to judge the result.
- Include the protective-film check on both sides of each light's polarizing sheet.
- Consider a live flat-field/uniformity metric, with feedback similar to the light-matching dialog's indications of how closely the lights match, to help users adjust their setup.
- Investigate how to distinguish glare reduction from illumination uniformity in that feedback; a single brightness score may not reliably measure both.
