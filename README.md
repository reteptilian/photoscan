# PhotoScan

See [ROADMAP.md](ROADMAP.md) for work slices, acceptance criteria, and progress.

PhotoScan remotely captures one or several prints on an iPhone, preserves the camera source on a Mac, and publishes a finished scan after crop review.

## Run

1. Open each Xcode project. Run PhotoScanCamera on a physical iPhone and PhotoScanDesk on the Mac.
2. Allow Camera and Local Network access. Keep the iPhone app in the foreground with both devices on the same Wi-Fi network.
3. On the Mac, open an existing archive folder as a project, or use **Project → New Project** to create one. A project is a large scanning effort, such as “Mom’s old photos”; no subject folders are required. PhotoScan reopens the last project and keeps up to ten recent project folders. If its drive is unavailable, reconnect it or open another project. Then choose the phone from Cameras.
4. Press **Capture**. If setup is incomplete, PhotoScan opens **Prepare to Scan** at the exact next prerequisite: archive folder, camera connection, light matching, gray balance, then flat field. Completed steps remain available after cancelling the guide. After calibration, replace the reference with your photos and press **Capture Photo**. Later presses of Capture scan immediately while calibration remains valid. The source is saved first and print boundary review opens automatically. Review every numbered suggestion, select a print to adjust its corners, Add Print for missed detections, and Remove false suggestions. Extract Prints saves each accepted boundary as an individual asset; overlapping boundaries must be adjusted or removed first. Explicit Skip Crop publishes the full frame. Cancel leaves the frame pending; Review Prints reopens review, and Skip Crop Review publishes the full frame.
5. Use the thumbnail browser to select finished prints or earlier unfinished captures, including after restarting the app. Review Prints resumes an unfinished capture or adjusts a selected finished print’s crop. Completed source frames are represented by their individual prints. Source and Finder actions apply to the previewed print.
6. Edit Metadata adds the original document date, title, description, labels, and people. Command-click or Shift-click to select multiple prints; batch metadata editing replaces only checked fields. Rotate Right applies to the selected finished prints. Accepted changes regenerate finished images from their preserved sources. Keyboard shortcuts: Command-I for metadata, Command-] for rotation; use the list’s arrow keys to move between scans.
7. Finished is the default preview. Source compares the untouched camera image. Show in Finder reveals the internal finished HEIC; Reveal Source opens the shared camera source. Use **Export Selected** or **Export Project** for flat-folder JPEG, HEIC, or 16-bit TIFF copies outside the project, with the date policy described below. Pending reviews are excluded. Existing export files are never replaced.

A pending scan has no finished preview or finished Finder action. If processing fails, the source remains saved. If regeneration fails, the previous finished preview, filename, and manifest remain valid. Reopen pending captures from **Needs review** in the browser, then choose **Review Prints**.

## Archive and Names

```text
<archive>/
  .archive.lock
  .next-index.json
  .photoscan-project.json       # friendly name and automatic capture sessions
  .photoscan-exports.json       # last exported revision, format, policy, and time
  <asset UUID>/
    unknown-date_000001.heic
    metadata.json
    sources/
      capture.heic              # capture.jpg for actual JPEG sources
  <extracted print UUID>/
    unknown-date_000002.heic
    metadata.json               # sourceAssetID references the captured UUID above
  _calibrations/
    <profile UUID>/
      reference.heic            # or reference.jpg
      profile.json             # flat field
      gray-balance.json         # gray balance, in its own profile directory
```

The UUID is the asset identity. Source bytes, including their camera metadata, remain exactly as received. HEIC is the default finished output; there are no separate corrected or cropped TIFF artifacts. A pending asset contains only sources/ and metadata.json.

Names use the original document date's actual precision: `1956-07-12_000042.heic`, `1956-07_000042.heic`, `1956_000042.heic`, or `unknown-date_000042.heic`. Indices start at 1, are padded to at least six digits, and remain stable through date edits. Approximate dates use the same token and retain their qualifier in metadata. Unknown dates never use the scan date. Gregorian dates are validated, including leap days; optional original time uses `HH:mm:ss` and requires an exact full day.

An archive-wide advisory process lock serializes writers. The allocator persists its next index before saving and checks existing asset manifests as well, so restarts and imported higher indices do not reuse an index. Failed saves may leave gaps. Duplicate asset IDs, indices, and destination filenames block writes. Indices are unique within an archive, not globally across independent archives. There is no import UI yet; manually introducing conflicting records will prevent their regeneration. Keep unrelated files outside asset directories.

Schema 2 metadata.json is authoritative. It records the UUID, stable index, capture/scan timestamp and camera settings, relative source relationship, document fields (including partial/uncertain dates and people), accepted recipe, complete calibration profiles with reference provenance, crop corners, quarter-turn rotation, and finished dimensions/revision/filename. The recipe keeps the calibration used at capture time; clearing or replacing an active calibration affects subsequent captures. Extracted prints carry sourceAssetID pointing to the captured UUID directory, with sourceFile relative to that shared frame. The frame records extractedAssetIDs and retains the camera bytes once; children have their own UUIDs, indices, metadata, recipes, and finished HEICs, with no sources/ copies. Keep the shared frame directory with its children. Its reserved index is not used for a finished print after extraction.

For internal finished HEICs, supported embedded metadata: IPTC ObjectName (title), CaptionAbstract (description/notes), Keywords (labels). EXIF DateTimeOriginal is written only when both an exact original day and original time are supplied. Day-only, partial, and approximate dates remain in metadata.json without an invented midnight. ImageIO dropped standalone IPTC DateCreated in the HEIC readback test, so this field is not treated as a supported embedding. No camera scan datetime is copied into the finished image's original-date fields. People and uncertainty remain in JSON. Metadata is read back and verified before publication, including removal of a previously supplied original datetime.

Processing decodes the oriented source into a floating-point linear-light pipeline, applies flat field, gray balance, perspective crop/edge trim, and rotation, then rasterizes once at 16-bit precision and encodes once per revision. The tested macOS HEIC encoder produces **10-bit** output from this input; JPEG is a lossy compatibility export and TIFF retains 16 bits. Exports also render from the source and accepted recipe rather than recompressing the finished HEIC.

Regeneration copies the asset into a hidden staging directory, renders and verifies the image and metadata there, then atomically swaps the entire asset directory with macOS `RENAME_SWAP`. The previous directory is removed only after a successful swap. Readers see a complete previous or new revision; failure leaves the previous directory intact. This requires a filesystem supporting atomic directory exchange (verified on the local filesystem; external/network archive volumes are unverified). A failed exchange preserves the previous revision. Interrupted staging directories may remain hidden; crash cleanup and power-loss durability are future reliability work. Do not modify an archive concurrently using software that ignores its lock.

Prototype archives are unsupported. Use a new archive folder; there is no migration, compatibility reader, or deletion of old user files.

## Projects, Review, and Export

The browser searches titles, notes, labels, people, dates, and scan numbers. Filter by Needs review, Missing dates, or Needs export; sort by newest capture, original date (unknown dates last), or stable scan number. New captures are grouped automatically into a session per app launch/project opening. Session grouping does not move images into subfolders. Existing captures without a session remain visible under All sessions. The project name defaults to its folder name and can be changed through Project → Rename Project without renaming asset directories.

Archive records and orientation-correct previews are loaded in background work. Sidebar thumbnails are limited to 180 pixels and selected previews to 1,600 pixels; originals remain full resolution. Individual unreadable records appear in the browser’s issues list without hiding healthy scans. Project → Show Project Folder in Finder is separate from opening/changing a project. Folder chooser presentation is asynchronous and logs presentation/completion and validation; the physical-testing chooser delay is not yet diagnosed.

Export offers three explicit original-timestamp policies:

- **Only exact recorded timestamps:** embed EXIF DateTimeOriginal only if the recorded date includes an exact day and time.
- **Fill with start of year / month:** use January 1 for a year-only date, or the first for a year/month date. Missing time becomes noon.
- **Fill with middle of year / month** (initial default): use July 1 for a year-only date, or the 15th for a year/month date. Missing time becomes noon.

An unknown year stays undated under every policy. Exact recorded day/time values are preserved. PhotoScan remembers your policy choice. Export filenames use the exported original date and stable scan number (for example, `1978-07-01_000042.jpg`). The timestamp has no invented timezone. No scan/capture date is substituted for an unknown original date.

Exported descriptions retain your notes and append the actual date knowledge and any assigned sorting timestamp when the recorded date lacks an exact timestamp or is approximate. For example, “Original date knowledge: approximately 1978. Month, day, and time unknown. Sorting timestamp: 1978:07:01 12:00:00, assigned during export …”. This text is generated from the recorded metadata each time; it does not accumulate in your notes. Recorded metadata and internal finished files remain unchanged by export. Exported JPEG, HEIC, and TIFF metadata are read back and verified; Google Photos/Immich import behavior is not independently verified.

Export history marks the saved revision as Exported, and subsequent edits as Changed since export. It does not track uploads, verify that an export still exists, or confirm remote backups. Exports are ordinary independent files; the project holds the original camera frames and editable recipes. Keep those project files while you need to redo crops. There is no automatic project deletion or upload integration.

Batch edits and exports run sequentially with a completed count on failure; already completed files remain valid. Export preflight checks all destination filenames before writing. To export changed scans again, choose a new destination folder or move existing exports first. The archive process lock protects individual publications; a whole batch is not a single transaction. Crash recovery remains S09.

## Capture and Camera Settings

Shared/ScanProtocol.swift is compiled into both targets. Bonjour discovery on the shared LAN and Network.framework TCP carry versioned, length-prefixed JSON headers followed by original image data, bounded to 100 MiB per message. Both apps exchange a `hello` before enabling capture, including app/build numbers, protocol version, and capabilities. App versions may differ; both must support protocol 1 and `capture.front`. Optional `capture.progress` reports phone capture/transfer stages; the Mac also shows incoming image progress and includes the last stage in capture timeouts. Optional `settings.lock` and `capture.settings` capabilities enable settings controls and calibration respectively (calibration requires both). Missing or incompatible handshakes close the connection with an update message; connection establishment (including Bonjour resolution) times out after 20 seconds, and the handshake times out after 10 seconds once TCP is ready. The Mac shows Connecting to camera, Checking camera compatibility, then Waiting for camera readiness; the final readiness message also has a 10-second deadline. A timeout leaves Capture disabled with a reconnect message rather than waiting indefinitely. Builds from before this handshake was introduced must be updated on both devices. Keep protocol 1 for backward-compatible optional fields/capabilities; increment it when commands, required fields, or their meaning change incompatibly. App/build numbers are shown in the Desk connection status tooltip for diagnostics. Peer-to-peer AWDL networking is disabled: both devices must use the same LAN (the Mac may use Ethernet). TCP keepalives and a 20-second retransmission deadline help release broken connections and the phone’s single-client slot. These changes are a mitigation for observed network-flow setup failures, not verified recovery from an iOS network subsystem failure. One Mac connects at a time. Disconnects and a 60-second capture timeout clear pending requests. Capture requests carry a frame ID and front/back role; reviewed front boundaries produce individual assets linked to that frame. Pairing is future work.

The iPhone uses the physical main wide-angle camera with flash off and quality prioritization, requesting the largest photo dimensions supported by the active format. Actual resolution depends on device and conditions. Preview and still orientation are portrait.

The Mac shows ISO, exposure, focus, white balance temperature/tint, and requested maximum dimensions. Capture requires light matching, gray balance, flat field, and locked settings by default. **Setup → Scan without Calibration** explicitly bypasses all calibration corrections for development testing, while still requiring locked camera settings and an archive folder. The bypass is visibly indicated and resets when the app quits. Every request includes the expected settings, which the updated phone checks before taking the photo. Lock Settings waits for autofocus, exposure, and white balance to settle for roughly half a second, then locks them. Settling times out after eight seconds. Unlock Settings restores automatic adjustment. Capture is disabled while a command is pending. Reconnecting reports the phone's current lock state.

Capture metadata records a device settings snapshot, including white balance gains. Optional photoISO and photoExposureSeconds come from the processed photo's EXIF and can differ from preview readings. Focus and white balance are device values. Locking uses AVFoundation's [device configuration API](https://developer.apple.com/documentation/avfoundation/avcapturedevice/lockforconfiguration/); exposure readings use [capture metadata](https://developer.apple.com/documentation/avfoundation/avcapturephoto/metadata).

Local TCP has no authentication or encryption; use a trusted network. Pairing and retryable delivery are future work. The selected project is remembered across app launches. A physical iPhone is required for capture/discovery validation.

For wireless testing after USB installation, stop the iPhone run in Xcode, unplug, launch PhotoScanCamera from the Home Screen, and then select it on the Mac. Start a fresh PhotoScan connection after changing network routes. The app uses TCP/Bonjour independently of Xcode’s debugger. Repeated `NECP_CLIENT_ACTION_ADD_FLOW [17: File exists]` / `Failed to create connection from listener` messages indicate an OS-level network-flow setup failure; the logs alone do not establish its cause. Both ordinary Wi-Fi and AWDL failures were observed during physical testing. If a fresh standalone launch still has those errors, restarting the phone is a useful way to test whether stale OS network state is involved.

Diagnostics are persisted without Xcode. The Mac **Logs** button reveals `diagnostics.log` in its sandbox Library/Logs/PhotoScan directory, normally `~/Library/Containers/name.esbensen.PhotoScanDesk/Data/Library/Logs/PhotoScan/diagnostics.log`. This file is directly readable by Codex during debugging; no console copy/paste is required for app diagnostics. Each log rotates at 2 MiB, retaining one `diagnostics.previous.log`. The phone stores its own log under Documents/Diagnostics and relays recent history (up to 64 KiB) plus live transport events to the Mac when `diagnostics.relay` is supported. Disconnected phone events remain local; **Prepare/Refresh Diagnostics**, then **Share Diagnostics** exports a stable snapshot for sharing to the Mac. App error messages are logged locally; failed file logging does not interrupt networking or capture. Apple’s internal Fig/Network framework messages are not copied into these files and still require system-console access.

Transport diagnostics also use the `PhotoScan` logging subsystem / `Transport` category, with a short connection ID. They record connection states, available interfaces and active interface types, viability changes, command receipt, camera completion, frame sizes, incoming progress in 5% steps, and TCP send completion. TCP send completion does not prove receipt by the remote app. Crop diagnostics record the reviewed asset ID, detector, raw confidence, normalized corners, and retained/discarded outcome. No image pixels or document metadata are logged. Hover over the Mac connection status to see the current path summary. Filter Xcode or Console output for PhotoScan to separate these events from framework messages.

## Calibration

Press Capture to enter the setup guide. With phone and lights fixed, complete Match Lights to establish final locked settings, then save gray balance. Replace the chart with a blank, flat, matte neutral sheet at the same height filling the entire frame, then Capture Flat Field. Avoid clipping; a moderately bright gray sheet works well. References are archived under _calibrations/. Replace the sheet with the print without moving the camera/lights, then press Capture Photo. Both corrections are applied automatically in calibrated mode. Camera & Calibration Details provides controls to repeat matching, unlock settings, or clear individual references.

Flat field smooths a low-resolution reference luminance grid and applies its mean-normalized reciprocal in linear light. Gains outside 0.25 to 4 and dark/clipped samples are rejected. It preserves color ratios and average reference brightness. Strong gains amplify noise and cannot recover clipped highlights; uneven paper, shadows, setup changes, or phone movement invalidate the reference even if settings match.

For DGK Color Tools DKC-Pro 5 x 7 inch gray balance, lock settings and Capture Gray Chart. Select the 12% or 18% target and drag a rectangle wholly inside that neutral patch. Use Gray Sample archives the original chart reference and profile. The chart capture is held for selection rather than creating a finished print asset. Its orientation-correct, at-most-1,600-pixel display preview is decoded once in background work; sampling and archival use the original full-resolution bytes. Avoid labels, patch borders, glare, and shadows. The neutral reverse side may serve as the 18% target; this is calibration, not back pairing.

Sampling uses oriented, normalized top-left coordinates. It rejects dark, clipped, or uneven samples and gains beyond 0.5 to 2. Mean-normalized RGB gains neutralize the selected patch while preserving measured luminance; reflectance labels do not force absolute brightness. Correct selection matters because the algorithm cannot establish that a colored patch is neutral. HEIC/JPEG tone mapping limits accuracy. Combined processing applies flat field first, then gray balance.

Active profiles last for the current connection and archive folder. Unlocking or disconnecting requires all calibration steps again. Changing archive folders clears the gray-balance and flat-field references; selecting the same folder preserves them; archived profiles and the recipes of existing scans remain intact. Loading profiles across sessions is S02. The manufacturer describes neutral targets in its [DKC-Pro guide](https://dgkcolor.tools/wp-content/uploads/2019/09/Complete-Guide-to-the-DKC-Pro-Color-Chart_Final.pdf). Multi-patch calibration awaits verified DKC-Pro reference information; do not substitute ColorChecker values.

## Match Lights

Update both apps to use **Match Lights** on the Mac. This is a relative camera color comparison, intended for two adjustable lights such as the SmallRig P96; it does not measure absolute Kelvin, calibrated Delta E, or spectral equivalence.

1. Choose an Archive Folder, connect the phone, and press Match Lights. Place a matte photographic gray card at the print plane, install the polarizers in their final positions, minimize ambient light, and let the lights warm up. Turn both lights on near the desired temperature. Drag in the live preview to select a uniform gray area.
2. Press **Settle & Lock Camera**. The app automatically enables adjustment, waits for focus/exposure/white balance to settle, then locks all three. The selected area can still be changed before saving A.
3. Turn off B, leaving A on at its chosen temperature and brightness. Wait for a stable average and press **Save Light A**.
4. Turn off A and turn on B. Adjust B’s temperature dial to minimize **Color difference**. The screen also shows warmer/cooler, green/magenta, brightness relative to A, live linear RGB, and the best stable score seen so far. Pause after each dial adjustment; the best score is informational, so return the dial to the best position before saving. Press **Save Light B**. A perfect match is not required, and a temperature-only dial may leave a tint difference.
5. Turn off B and restore A alone. **Confirm Light A** requires its color score to repeat within 1.0 and brightness within 8% of the reference. These are practical repeatability tolerances, not color-accuracy guarantees. If it does not repeat, check the setup or restart.
6. Turn both lights on and press **Set Final Exposure**. Only exposure adjusts; focus and white-balance gains remain locked. Wait for a fresh, valid, stable sample after the adjustment. **Continue to Gray Balance** captures the chart for neutral-patch selection. The main setup guide first asks you to position and capture the gray chart, then to capture a flat-field reference with a uniform neutral sheet filling the frame. Ordinary scanning remains disabled until both references are ready.

Measurements use the same normalized image rectangle, decode into linear sRGB, and compare RGB divided by its channel sum, keeping color and brightness separate. The score is 100 times the Euclidean distance between the normalized RGB triples. A stable average requires at least five samples spanning 1.2 seconds within a rolling 2.5-second window, with bounded color/brightness variation. Dark, near-clipped, uneven, stale, and unstable samples cannot be saved. A brief loss of samples clears the average. The physical camera supplies an on-demand portrait PNG preview with its longest side at most 480 pixels, at roughly three updates per second; preview encoding stops after requests stop. Calibration still uses full-resolution still captures.

Camera settings stay locked after the flow. Changing settings, unlocking, disconnecting, or a camera-session interruption invalidates affected references. Each phone session has an identity that changes on interruption, preventing the same numerical settings from silently reviving old calibration. Calibrated scanning always requires the flow and both calibration references. Cancelling preserves completed valid steps and returns to the guide; it never takes a photo automatically. Reconnection requires matching and references again. Changing archive folders clears gray-balance and flat-field references; selecting the same folder preserves them. References and scans already archived remain intact.

The app cannot detect a physically moved light/card/polarizer or a changed light dial after matching; rerun calibration after those changes. Processed phone previews and stills can differ, and equal gray readings do not guarantee equal rendering of all photo colors. Physical validation of the cross-polarized P96 setup remains necessary.

## Print Review

Detection combines [Vision document segmentation](https://developer.apple.com/documentation/vision/vndetectdocumentsegmentationrequest) with [rectangle detection](https://developer.apple.com/documentation/vision/vndetectrectanglesrequest), showing up to eight suggestions after consolidation. Substantially smaller candidates (area below 75% of an enclosing candidate) at least 90% contained within a larger boundary are suppressed as interior details. Near-duplicate rectangles (intersection over union at least 75%) compete by Vision confidence; ties retain detector order, with document segmentation considered first. Confidence is a heuristic, not a calibrated probability of print-edge accuracy, especially across different detectors. Ambiguous partial overlaps remain for review. Frames, chart patches, or background edges may still be detected; review is required. With no detection, the manual starting box is explicitly identified. All suggestions are shown together; select a numbered print or use the picker to drag its four handles. Add Print supplies manual starting handles for a missed detection. Remove discards a false suggestion. Empty, invalid, or overlapping selections block extraction; touching edges are allowed.

The cached 1,600-pixel review image includes the accepted calibration but no crop or rotation. Acceptance renders the full-resolution source through the same calibration recipe and [perspective correction](https://developer.apple.com/documentation/coreimage/ciperspectivecorrection). Each edge trims inward by 2.5% of the shorter rectified side, rounded up, favoring a small loss of print over visible background/shadows. Recorded corners describe the boundary before trim. Crossed or out-of-image corners are rejected. Each reviewed boundary produces a separate finished print linked to the shared full-resolution frame. Extraction stages and verifies every output before publishing under the archive lock; a failed render or write rolls back the batch and leaves review open for retry. Repeated extraction of a completed frame is rejected. After extraction, the browser selects the first result; select other prints for individual or batch editing. Batch publication is not atomic across all child directories: process termination during publication can leave orphan children; crash recovery remains S09. Results from earlier captures and cancelled reviews can be reopened from the project browser after restart.

## Verification

For desktop UI development without an iPhone, run PhotoScanCamera in an iOS Simulator. It automatically uses a mock camera, skips camera permission, and advertises as **PhotoScan Mock Camera**. Select it in PhotoScanDesk and capture normally; each capture transfers a 1200 × 1600 neutral gray JPEG through the production protocol. Keep the Simulator app running. The mock streams fixed simulated camera settings and supports Lock/Unlock Settings. Use Capture to follow the complete calibration guide, or enable Setup → Scan without Calibration and lock settings for quick crop testing. Calibration reference captures require completed light matching. For gray balance, drag a rectangle anywhere inside the uniform gray image and use either target. These synthetic references exercise capture, selection, profile storage, applied corrections, and clearing profiles on unlock; they do not validate physical calibration accuracy. A blank image exercises manual crop review rather than print detection. Physical iPhones continue to use the real camera.

MockCameraSmoke runs the production mock engine and calibration algorithms in a booted iOS Simulator. It checks advertised capabilities, initial settings, locking, capture metadata, flat-field and gray-balance profiles, matching subsequent captures, combined correction, and invalidation after unlocking. For an Apple Silicon Mac:

```sh
xcrun --sdk iphonesimulator swiftc -target arm64-apple-ios17.0-simulator -module-cache-path /tmp/photoscan-module-cache -parse-as-library Shared/ScanProtocol.swift PhotoScanCamera/PhotoScanCamera/CameraEngine.swift PhotoScanDesk/PhotoScanDesk/{FlatField,GrayBalance}.swift Tests/MockCameraSmoke.swift -o /tmp/photoscan-mock-smoke
xcrun simctl spawn booted /tmp/photoscan-mock-smoke
```

CaptureSetupSmoke checks all 256 combinations of the main readiness conditions, the default calibration requirement and explicit testing bypass, missing capabilities/settings, and bounded, orientation-correct chart previews without changing original dimensions:

```sh
swiftc -module-cache-path /tmp/photoscan-module-cache -parse-as-library PhotoScanDesk/PhotoScanDesk/{CaptureSetup,GrayChartPreview}.swift Tests/CaptureSetupSmoke.swift -o /tmp/photoscan-capture-setup-smoke
/tmp/photoscan-capture-setup-smoke
```

LightMatchingSmoke checks brightness-independent comparison, sampling orientation, invalid sample rejection, stability and stale-window handling, protocol round trips, the full guided controller sequence, preservation of focus/white balance during the final-exposure transition, and camera-session invalidation:

```sh
swiftc -module-cache-path /tmp/photoscan-module-cache -parse-as-library Shared/ScanProtocol.swift Shared/LightMeasurement.swift PhotoScanDesk/PhotoScanDesk/LightMatchController.swift Tests/LightMatchingSmoke.swift -o /tmp/photoscan-light-matching-smoke
/tmp/photoscan-light-matching-smoke
```

MockCameraSmoke also checks preview/settings correspondence, automatic matching preparation, final exposure, and rejection of capture with stale expected settings.

Build both schemes (camera: generic iOS device, desk: macOS). DiagnosticsSmoke verifies file persistence, bounded rotation, immutable share snapshots, failed writes and recovery. ConnectionSmoke verifies diagnostic relaying without recursion and additionally verifies two consecutive 4 MiB image frames with a settings message between them and partial/completed transfer progress using the production TCP options. Synthetic tests require macOS image/Vision services; a restricted execution sandbox may block them. Use a writable Swift module cache if the default cache is unavailable.

ArchiveFolderSmoke checks bookmark restoration in a fresh process, folder switching, invalid selections, unavailable folders, corrupt bookmarks, and recovery. It requires access to the macOS bookmark service. Also check the signed app manually: first-launch picker, cancellation and setup button, quit/relaunch with a selected folder, and relaunch with an archive drive disconnected.

```sh
swiftc -module-cache-path /tmp/photoscan-module-cache -parse-as-library PhotoScanDesk/PhotoScanDesk/ArchiveFolderSelection.swift Tests/ArchiveFolderSmoke.swift -o /tmp/photoscan-archive-smoke
/tmp/photoscan-archive-smoke
```

```sh
swiftc -module-cache-path /tmp/photoscan-module-cache -parse-as-library Shared/ScanProtocol.swift Tests/ProtocolSmoke.swift -o /tmp/photoscan-protocol-smoke

# Local loopback TCP handshake and timeout checks (requires network access).
swiftc -module-cache-path /tmp/photoscan-module-cache -parse-as-library Shared/ScanProtocol.swift Tests/ConnectionSmoke.swift -o /tmp/photoscan-connection-smoke
/tmp/photoscan-connection-smoke
/tmp/photoscan-protocol-smoke

# Local loopback TCP handshake and timeout checks (requires network access).
swiftc -module-cache-path /tmp/photoscan-module-cache -parse-as-library Shared/ScanProtocol.swift Tests/ConnectionSmoke.swift -o /tmp/photoscan-connection-smoke
/tmp/photoscan-connection-smoke

# Repeat with FlatFieldSmoke, GrayBalanceSmoke, PrintCropSmoke, MultiPrintSmoke, or FinishedOutputSmoke.
swiftc -module-cache-path /tmp/photoscan-module-cache -parse-as-library Shared/ScanProtocol.swift PhotoScanDesk/PhotoScanDesk/{FlatField,GrayBalance,PrintCrop,ScanArchive,ProjectLibrary}.swift Tests/FinishedOutputSmoke.swift -o /tmp/photoscan-finished-smoke
/tmp/photoscan-finished-smoke
```

MultiPrintSmoke covers two-print detection, confidence selection between near duplicates, interior suppression including rotated prints, ambiguous-overlap preservation, manual selection, overlapping/duplicate/contained boundaries, shared source preservation and calibration provenance, independent child regeneration/export, repeated extraction rejection, and failed second-crop rendering with retry.

FinishedOutputSmoke covers pending publication, JPEG/HEIC source preservation, embedded metadata readback/removal, unknown/partial/approximate/exact dates, repeated date changes, rotation, invalid recipes, blocked writes, existing-name rejection, duplicate indices/IDs, concurrent allocation in fresh processes, JPEG export, and 16-bit TIFF export. Calibration/crop tests cover combined processing, perspective dimensions, orientation, trim, and failed revision preservation.

Physical iPhone capture, real-print crop accuracy, calibration accuracy, and Apple Photos import of finished metadata remain S01 validation work. Both apps build and synthetic checks pass; this is distinct from physical verification.

ProjectLibrarySmoke checks project/session persistence, metadata patches, automatic timestamp filling, unknown/exact dates, preserved date knowledge and notes, JPEG/HEIC/TIFF metadata readback, unchanged archive manifests, bounded thumbnails, export status after edits, batch destination collisions, shared-frame browsing, and damaged-record isolation:

```sh
swiftc -module-cache-path /tmp/photoscan-module-cache -parse-as-library Shared/ScanProtocol.swift PhotoScanDesk/PhotoScanDesk/{FlatField,GrayBalance,PrintCrop,ScanArchive,ProjectLibrary}.swift Tests/ProjectLibrarySmoke.swift -o /tmp/photoscan-library-smoke
/tmp/photoscan-library-smoke
```

LibraryModelSmoke checks browser restoration, selecting finished and pending scans, independent batch metadata/rotation, validation errors, resuming a pending scan, search/filter behavior, and clearing the selection on project switch. It uses isolated temporary archives and defaults, and requires macOS bookmark/image services:

```sh
swiftc -module-cache-path /tmp/photoscan-module-cache -parse-as-library Shared/ScanProtocol.swift Shared/LightMeasurement.swift PhotoScanDesk/PhotoScanDesk/{FlatField,GrayBalance,PrintCrop,ScanArchive,ProjectLibrary,ArchiveFolderSelection,DeskModel,CaptureSetup,GrayChartPreview,LightMatchController}.swift Tests/LibraryModelSmoke.swift -o /tmp/photoscan-library-model-smoke
/tmp/photoscan-library-model-smoke
```
