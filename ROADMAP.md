# PhotoScan Work Slices

Living specification and progress tracker. Last updated: 2026-12-03.

## How to Maintain This Document

- Refine a slice's scope and acceptance criteria before implementation.
- Update its status, checkboxes, verification evidence, and remaining issues as work proceeds.
- Mark a slice done only when its acceptance criteria are verified. Distinguish automated checks from physical-device validation.
- Add links to relevant commits, tests, or supporting documents when available.
- Reorder or split slices as we learn; keep slice IDs stable so references remain useful.

Statuses: **Planned**, **Ready**, **In Progress**, **Waiting**, **Done**.

## Current Baseline

Implemented capabilities, with physical validation still incomplete:

- iPhone main-camera preview and full-resolution capture triggered from the Mac.
- Bonjour discovery, connection, image transfer, and front-only source/finished asset archives.
- Reviewed finished HEIC outputs, stable date/index naming, manual metadata, rotation, and JPEG/16-bit TIFF exports.
- Remote focus, exposure, and white-balance locking with settings recorded in metadata.
- Flat-field calibration and DKC-Pro neutral gray balance, with corrected TIFFs alongside originals.
- Print detection, manual corner adjustment, and perspective-corrected cropping.
- Synthetic protocol, calibration, crop, and archive tests.

User-confirmed: discovery and connection work after selecting the phone from the Cameras menu; a real image was captured and saved. Calibration accuracy and cropping on real prints remain unverified. Full multi-patch color calibration is deferred until the DKC-Pro charts arrive and their reference information can be checked.

See [README.md](README.md) for the current workflow, limitations, and test commands.

Capture-first guidance (2026-12-03): implemented a resumable prerequisite guide with mandatory session light matching/gray balance/flat field, an explicit launch-only uncalibrated testing mode, and cached chart display previews. Desktop build and synthetic readiness, preview, light-matching, and gray-balance checks pass. UI checks cover the guide and target switching/rectangle selection on a generated 48-megapixel chart. Physical workflow and responsiveness verification remain in S01.

See [physical testing follow-ups](FIELD_NOTES.md) for the 2026-11-30 session findings on crop reliability, calibration responsiveness and guidance, orientation, and archive usability.

## Slice Tracker

| ID | Slice | Status | Dependencies / Notes |
| --- | --- | --- | --- |
| S10 | Finished outputs, naming, and metadata | Done | Automated checks passed; physical workflow validation continues in S01 |
| S01 | Validate the current workflow | Ready | Validate S10 with a physical iPhone and real prints |
| S02 | Persistent calibration profiles | Planned | Build on S01 findings |
| S03 | DKC-Pro multi-patch color correction | Waiting | Charts and verified reference data |
| S04 | Multi-print extraction | Done | Automated checks passed; real-print/UI validation remains S01 |
| S05 | Efficient batch scanning | Planned | S04 and S10; archive/session decisions |
| S06 | Metadata and OCR | Planned | Stable per-print assets |
| S07 | Archive browsing and export | Implemented; physical workflow validation pending | Metadata contract from S06 |
| S08 | Front/back pairing | Planned | Optional; S04 and S05 for batch matching |
| S09 | Reliability and packaging | Planned | Incremental fixes throughout; final release checks |
| S11 | Guided light matching | Done | Automated checks; physical P96 repeatability validation remains S01 |
| O01 | Live Mac preview | Planned | Optional; prioritize if phone positioning is cumbersome |

The order is a default, not a strict dependency chain. S10 comes first despite its ID; IDs remain stable when priorities change. S03 can proceed when its reference information is available. Reliability fixes should happen when needed rather than wait for S09.

Archive compatibility policy: previously saved prototype archives do not need to remain readable. Replace obsolete code, tests, and documentation rather than adding migration, legacy readers, or compatibility branches. This does not authorize deleting existing user files.

## Slice Specifications

### S10: Finished Outputs, Naming, and Metadata

Goal: make the default image the finished scan, with all accepted processing and supported metadata applied, while clearly separating the untouched camera source.

Implemented layout:

```text
<asset-id>/
  <orig_doc_date>_<index>.heic
  metadata.json
  sources/
    capture.heic
```

The asset ID remains the internal identity; the human-readable filename is not an identifier. Keep the original camera bytes under sources/ using their actual format/extension, including JPEG when applicable. Future multi-print assets should reference their shared source frame rather than require duplicate originals.

Naming scheme (user-confirmed 2026-10-07): use a date token with the precision actually known, such as 1956-07-12, 1956-07, or 1956, followed by a zero-padded index. For example, 1956-07-12_000042.heic. Use unknown-date_000042.heic when the original document date is unknown; do not substitute the scan date or invent a month/day. Preserve approximate-date qualifiers in metadata. Indices start at 1 and are padded to at least six digits; larger indices retain all digits.

Allocate the index persistently across the archive, keeping it stable for an asset's lifetime. Check for collisions when allocating, renaming, importing, or exporting; never overwrite another asset. This improves filename uniqueness within an archive but does not promise global uniqueness across independently created archives. Changing the document date can rename the finished file while retaining its index and asset ID.

Storage and processing contract:

- HEIC is the default finished output. JPEG is a compatibility export; 16-bit TIFF is an optional editing/archive export, not the default crop artifact.
- Render from the preserved source at high precision, applying the accepted luminance correction, gray balance or color correction, crop, and rotation in one pipeline. Encode the finished image once per revision, rather than processing an already-compressed final image.
- Publish the final image after crop review is accepted or explicitly skipped. Show a pending state while processing/review is incomplete; an uncropped source must not silently stand in for a completed crop.
- Embed supported labels, title/description, original photo/document datetime, and other supported metadata in the finished file. Add the minimal manual metadata editing needed for this slice; S06 expands the model and adds OCR.
- Keep metadata.json authoritative for date precision/uncertainty, people, processing recipe, calibration provenance, source relationships, and fields that cannot be reliably embedded. Record the scan timestamp separately from the original document date.
- Regenerate the finished output when accepted edits change. Update filenames, metadata, and references consistently; preserve the previous valid revision if rendering or writing fails.
- Previews and Show in Finder should default to the finished output. Original comparison must explicitly refer to the preserved source.

Acceptance criteria:

- [x] Implement the new source/final layout and a documented, collision-safe date/index naming scheme, including unknown and partial dates.
- [x] Produce one default HEIC with all accepted processing applied, preserving source bytes exactly.
- [x] Embed supported manual metadata and verify it by reading the output back, including correct original-date versus scan-date handling.
- [x] Make capture, crop acceptance, metadata edits, previews, and Finder actions use the same finished-output contract.
- [x] Verify failed regeneration, repeated edits, date changes, restart-safe index allocation, and duplicate-name handling without losing an existing valid output.
- [x] Remove obsolete front.heic-as-source assumptions, per-stage corrected/cropped TIFF publication, superseded archive fields, and redundant rendering/writing paths. Update tests and README to the new contract.
- [x] Do not implement migration or backwards compatibility for old prototype archives.

Verification / progress (2026-10-07): implemented and verified by automated macOS checks. Both Xcode schemes build (Mac Debug and generic iOS device, signing disabled). ProtocolSmoke, FlatFieldSmoke, GrayBalanceSmoke, PrintCropSmoke, and [FinishedOutputSmoke](Tests/FinishedOutputSmoke.swift) pass. Tests cover source byte preservation for JPEG and HEIC, combined calibration/crop behavior, orientation/dimensions, metadata readback/removal, unknown/partial/approximate/full dates, repeated edits/renames, failed rendering and blocked writes, duplicate IDs/indices/names, fresh concurrent process allocation after restart, and JPEG/16-bit TIFF exports. Integration of capture, acceptance/skip, metadata editing, previews, and Finder actions is implemented and compiled; physical UI/camera validation remains S01.

HEIC storage depth reads back as 10 bits on the tested Mac; processing is floating-point linear light with one 16-bit rasterization before encoding. IPTC title, description, and keywords and EXIF exact original datetime round-trip. ImageIO dropped standalone IPTC DateCreated during HEIC verification, so date-only/partial/approximate values remain authoritative in JSON; no invented time or scan date is embedded. People, uncertainty, complete calibration provenance, and the recipe also remain in JSON.

Publication uses an archive process lock and an atomic macOS directory exchange after staged rendering/metadata verification. Previous valid revisions survive failures. External/network volumes, power-loss durability, crash-staging cleanup, physical print accuracy, and Apple Photos metadata import remain unverified. Pending assets persist on disk but reopening them in the UI belongs to S07. No prototype migration or compatibility code was added. See [README.md](README.md) for the workflow, metadata contract, and verification commands.

### S01: Validate the Current Workflow

Goal: make the existing single-print workflow dependable and understandable with real hardware.

- [ ] Test repeated captures, locking/unlocking, and calibration with real prints on the iPhone 17 Pro.
- [ ] Check crop boundaries, orientation, perspective correction, and saved image dimensions against real examples.
- [ ] Make discovery, connection, processing, and failure states clear; verify reconnect behavior.
- [ ] Document the tested hardware setup, results, and unresolved issues.

Verification / progress: basic real capture confirmed; calibration and crop checks pending.

### S02: Persistent Calibration Profiles

Goal: reuse a scanning setup across sessions without accidentally applying an unsuitable profile.

- [ ] Load saved flat-field and gray-balance profiles and show the active profile identity.
- [ ] Check camera/settings compatibility and require confirmation that lighting and physical setup are unchanged.
- [ ] Remember the archive folder across launches with appropriate macOS access handling.
- [ ] Verify profile loading, missing references, incompatible settings, and app restart behavior.

Verification / progress: not started. Existing reference images and profiles are archived, but active profiles are currently session-only.

### S03: DKC-Pro Multi-Patch Color Correction

Goal: correct broader color errors using the user's DKC-Pro 5 x 7 inch charts.

- [ ] Verify the chart's own patch values, numbering, reference white point, and applicable revision.
- [ ] Provide patch selection and sampling with rejection of unusable or clipped samples.
- [ ] Fit and save a color matrix with reference provenance and fit-quality information.
- [ ] Support before/after review and integration with flat-field correction without double-applying gray balance.
- [ ] Verify synthetic behavior and results with the physical chart; preserve originals on failure.

Verification / progress: waiting for chart arrival and reference verification. Neutral gray balance is already implemented. Do not substitute Macbeth/X-Rite ColorChecker values or silently assume an unspecified white point.

### S04: Multi-Print Extraction

Goal: turn one capture containing several prints into individual archive assets.

Scope: review all detected suggestions on the calibrated full frame, select a print to adjust its corners, add missed prints manually, and remove false detections. Require valid, non-overlapping boundaries before extraction; touching edges are allowed. Preserve the source frame once, and publish each reviewed print as an independently editable finished HEIC with its own UUID and stable archive index. Explicit Skip Crop still publishes the full frame.

- [x] Review, add, adjust, and remove detected print boundaries before extraction.
- [x] Save each accepted print as a separate asset linked to the original frame and calibration provenance.
- [x] Verify missed detections, overlapping candidates, extraction failures, and preservation of the source frame.

Verification / progress (2026-10-07): implemented. Mac Debug and generic iOS device schemes build with signing disabled. [MultiPrintSmoke](Tests/MultiPrintSmoke.swift), PrintCropSmoke, and FinishedOutputSmoke pass. Synthetic checks cover two-print detection, manual selections, empty/duplicate/partial/contained overlaps, touching boundaries, shared source bytes, independent indices, calibration provenance, child regeneration and TIFF export, repeated-extraction rejection, and a second-crop rendering failure followed by successful retry. The UI shows numbered boundaries, selected corner handles, add/remove controls, validation errors, and a picker for the extracted prints; it keeps review open on extraction failure. UI integration is compiled; physical interaction and real-print detection/crop accuracy remain S01.

Storage: the captured UUID directory retains sources/ and metadata.json as the shared frame record, with extractedAssetIDs after success. Children carry sourceAssetID and the frame-relative sourceFile, the original capture information, and a complete processing recipe. They contain no duplicate sources/. All outputs are rendered and verified in hidden staging before publication under the archive lock. Write failures roll back newly published children and preserve the frame record. Index reservations may leave gaps, including the frame's reserved index. Successful extraction is one-shot; subsequent crop, metadata, rotation, preview, Finder, and export operations target individual prints.

Follow-up (2026-10-07): physical feedback showed near-duplicate and interior rectangle suggestions. Detection now consolidates candidates by polygon intersection, favoring outer boundaries while retaining ambiguous partial overlaps for review. MultiPrintSmoke verifies inset duplicates, interior details, rotated containment, and separate/partially overlapping prints. Connection setup now has a 20-second deadline before TCP readiness, separate connection/compatibility/readiness status messages, and a 10-second post-handshake readiness deadline; the previous handshake timer did not cover Bonjour/TCP establishment. Subsequent user testing reported normal connection/capture timing and successful multi-print extraction. A slightly oversized crop prompted another adjustment: near duplicates now compete by Vision confidence (stable detector ordering on ties), while substantially smaller contained rectangles are still removed. Candidate scores/corners and retention decisions are logged for further physical tuning. Confidence is not a calibrated probability of edge accuracy.

Remaining issues: batch publication uses several directory moves followed by an atomic frame-record exchange; process termination/power loss between those operations can leave orphan children. Crash recovery and archive reopening remain S09/S07. Physical UI, camera, calibration, and real-print overlap/detection validation are pending. No new calibration-target implementation, archive migration, or batch-session browser was added.

### S05: Efficient Batch Scanning

Goal: scan a stack efficiently while keeping corrections and retakes organized.

- [ ] Provide a session view with thumbnails, progress, and predictable asset naming.
- [ ] Support retakes and rotation with an explicit policy for preserving or replacing prior versions, using S10's source/final contract.
- [ ] Verify a complete multi-capture session, including recovery from a failed capture.

Verification / progress: not started.

### S06: Metadata and OCR

Goal: make scanned assets searchable and understandable without losing uncertain information.

- [ ] Add editable titles, dates, people, and notes to a versioned metadata contract.
- [ ] Recognize text while retaining the source and allowing correction of uncertain OCR.
- [ ] Verify metadata persistence, finished-output metadata updates, and OCR editing.

Verification / progress: not started. Build on S10's manual metadata and date-precision model. No legacy archive compatibility layer is required.

### S07: Archive Browsing and Export

Goal: quickly review saved scans, record dates, and export viewing copies outside PhotoScan.

- [x] Named folder-backed projects with New/Open/Recent actions and automatic capture sessions.
- [x] Browse saved finished prints and pending reviews across app restarts, with thumbnails, search, filters, and sorting.
- [x] Individually revise crops; batch-edit checked metadata fields and rotate selected finished prints.
- [x] Flat-folder selected/project export to JPEG, HEIC, and 16-bit TIFF, refusing existing filenames.
- [x] Explicit date-filling policy for chronological sorting; preserve actual date knowledge in recorded metadata and exported descriptions.
- [x] Track exported revisions and edits requiring re-export, independently of upload status.
- [ ] Validate sustained physical scanning/review/export on a real collection and external archive drive.

Verification / progress (2026-12-03): ProjectLibrarySmoke and LibraryModelSmoke cover saved-work reopening, sessions, pending reviews, batch editing, preserved metadata, export date policies/readback, revision tracking, collision protection, shared-frame browsing, and damaged-record isolation. FinishedOutputSmoke regression passes. Desktop build passes. An isolated native preview verified the browser, multiple selection, batch editor, and export policy dialog/chooser presentation. Destination-specific Google Photos/Immich import verification is deferred; it is not required for this initial workflow. Earlier S06/S06a notes about archive reopening describe the state before this slice. Interrupted extraction recovery remains S09.

### S08: Front/Back Pairing

Goal: attach back images and their information to the correct front asset when needed.

- [ ] Add back capture without breaking existing front-only records.
- [ ] Support spatial pairing for batches flipped in place and manual correction of matches.
- [ ] Verify missing backs, changed layouts, retakes, and export behavior.

Verification / progress: not started; optional priority. Capture requests already carry an asset ID and front/back role, but the current writer creates new assets rather than updating existing ones.

### S09: Reliability and Packaging

Goal: make the apps trustworthy for sustained use and straightforward to install.

- [ ] Add device pairing and define the connection authentication/security model.
- [ ] Add acknowledged delivery and interrupted-transfer recovery, preventing duplicate or lost assets.
- [ ] Verify permission denial, disconnects, insufficient storage, and recovery across app restarts.
- [ ] Produce installable builds and document supported versions and release verification.

Verification / progress (2026-10-07): incremental connection recovery and diagnostics implemented after physical failures. Shared-LAN Bonjour/TCP replaces AWDL opt-in; keepalives and a bounded retransmission deadline release broken peers. Optional capture.progress messages, incoming frame progress, path/state logs, and last-stage timeout errors distinguish camera processing from transfer. Persistent rotating app logs, optional diagnostics.relay phone history/live transport forwarding, a Mac Logs button, and phone snapshot sharing now support direct diagnosis without console copy/paste. DiagnosticsSmoke verifies rotation, snapshots, write failure and recovery; ConnectionSmoke verifies non-recursive relay during bulk transfer. Internal Apple framework logs are still system-console data. Physical logs showed repeated NECP flow creation failures (`File exists`) on Wi-Fi and AWDL; underlying cause remains unverified, though the next user run reported normal connection/capture timing. ConnectionSmoke covers connection/handshake deadlines, consecutive 4 MiB transfers, and transfer progress; ProtocolSmoke covers capability negotiation. Current transfer is local TCP with no authentication; failures require a new capture. Address concrete reliability issues in earlier slices as they arise.

### S11: Guided Light Matching

Goal: match two adjustable lights through the final cross-polarized scanning setup, with automatic camera locks and explicit calibration invalidation.

Scope: on-demand low-resolution sampling preview; gray-area selection; automatic settling/locking with both lights on; saved A, live B comparison, best score and separate brightness; A repeatability check; final exposure-only adjustment; locked gray-balance and flat-field references before scanning. No absolute Kelvin, spectral measurement, or automatic physical-light control.

- [x] Automatically lock focus, exposure, and white balance, keeping the same settings throughout A/B comparison.
- [x] Compare averaged brightness-normalized linear RGB; show warmth/tint, brightness, and best stable match.
- [x] Reject dark, clipped, uneven, unstable, stale, or incompatible measurements; require a fresh A recheck.
- [x] Finalize exposure while preserving focus and white balance, and keep scanning locked to the final references.
- [x] Invalidate on changed settings, unlock, disconnect, or session interruption; check expected settings on the phone before capture.
- [x] Verify the workflow, sampling, wire format, and mock camera engine; build both app schemes.

Verification (2026-11-14): LightMatchingSmoke, ProtocolSmoke, and updated Simulator MockCameraSmoke pass. ConnectionSmoke and GrayBalanceSmoke also pass; the latter had one transient exact floating-point equality failure and passed unchanged on rerun. Both app schemes build with signing disabled. The Match Lights screen was rendered offscreen and visually inspected. Physical P96 color matching, preview/still repeatability, actual interruption recovery, and hands-on UI validation remain S01. Matching gray cannot guarantee identical spectral rendering of colored originals. See README for the guided steps and limitations.

### O01: Live Mac Preview

Goal: frame and position prints while looking at the Mac.

- [ ] Stream a bounded-resolution preview without compromising full-resolution still capture.
- [ ] Show preview connection state and handle interruption/reconnection.
- [ ] Verify latency, orientation, and capture behavior on the physical devices.

Verification / progress: optional; a natural fit between S02 and S04 if positioning becomes a bottleneck.

## New Slice Template

Copy this section when adding future work:

```markdown
### SXX: Slice Name

Status: Planned
Goal:
Dependencies:
Scope:
Deferred work:

Acceptance criteria:
- [ ] Observable outcome
- [ ] Relevant failure/recovery behavior
- [ ] Verification completed

Verification / progress:
Open decisions / remaining issues:
Links to commits, tests, or supporting documents:
```

## Decision Log

| Date | Decision |
| --- | --- |
| 2026-10-07 | Preserve original camera bytes under sources/; publish one clearly named finished image with processing and supported metadata applied. |
| 2026-10-07 | Use DKC-Pro-specific references for future color fitting; keep neutral gray balance separate. |
| 2026-10-07 | Hold multi-patch color fitting pending reference verification; implement reviewed print cropping first. |
| 2026-10-07 | Implement S04 ahead of calibration-target work; retain one shared source frame and independently editable extracted prints, requiring overlap review before publication. |
| 2026-10-07 | Prioritize the finished-output contract (S10), then physical validation and persistent profiles. |
| 2026-10-07 | Plan final filenames around original document date plus a stable index; handle unknown/partial dates without substituting the scan date. |
| 2026-10-07 | Old prototype archives need no backwards compatibility; remove obsolete code instead of maintaining migration or legacy paths. |
| 2026-10-07 | Confirm YYYY-MM-DD / YYYY-MM / YYYY / unknown-date tokens with an archive-wide index padded to at least six digits; preserve approximate qualifiers in JSON. |
| 2026-10-07 | Publish only after accepted/skipped crop review; encode one HEIC from the preserved source and recipe, then atomically exchange the asset directory. Embed exact original datetime only when time is supplied; date-only/partial/uncertain dates remain in JSON after standalone IPTC date failed HEIC readback. |
