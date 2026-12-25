# VetECG Analyzer 🫀

Aplicación iOS nativa para digitalizar y analizar electrocardiogramas de perros y gatos.

## Estado
**Prototipo técnico experimental — digitalización automática v0.1 + editor manual.** El flujo de la aplicación iOS utiliza un editor WebKit sin conexión, con fotografía/selección manual y superposición de señales. Ahora incorpora un módulo `ECGAutoRecognizer.js` que reconstruye la línea de tinta de una franja de derivación II y **propone** los comienzos/picos/finales de P, QRS y T. Permite corrección táctil y muestra valores orientativos de frecuencia, P, PR, QRS, QT y T. Se puede seleccionar un P–QRS–T manual como referencia de morfología para ajustar únicamente límites ya detectados en complejos similares. Incluye selección opcional del color del trazado.

**No son diagnósticos ni mediciones clínicamente validadas.** La delimitación, los ritmos y los errores de digitalización deben revisarse por un veterinario. La búsqueda de P no conducidas, arritmias y cuantificación confiable del ST continúa pendiente de validación.
Para ejecutar tres pruebas sintéticas: `node scripts/test_ecg_auto_recognition.js`. Son pruebas de funcionamiento, **no** evidencia de sensibilidad o especificidad veterinaria.

## Funcionalidades previstas y acordadas
- Fotografía guiada (nivel mediante Core Motion) o normal; importación desde Fotos y Archivos.
- Imágenes de DII, I/II/III o las seis derivaciones frontales; asignación automática asistida y manual.
- Selección de uno o varios colores, tolerancia y edición de artefactos.
- Calibración independiente X/Y con lupa, cursores y ajuste fino; 25/50 mm/s, 5/10/20 mm/mV.
- Detección asistida de P, QRS y T con anotaciones editables, deshacer/rehacer y exclusión de segmentos dudosos.
- Medias, rangos y variabilidad, eje eléctrico cuando sea válido, ritmo y arritmias frecuentes (por validar).
- Varios archivos por estudio; ficha perro/gato con raza, edad y peso; identificador opcional, fecha, etiquetas, historial local.
- PDF con ECG anotado, PNG, CSV y JSON.

## Prototipo incluido
Incluye pantalla SwiftUI, importación de fotos y cámara, indicador de inclinación respecto a horizontal, calibración básica, selección de color del trazado, extracción experimental y cálculo de RR/FC cuando la señal lo permita.
Las funciones clínicas restantes son parte del plan y **no están implementadas**.

## Construcción
El repositorio utiliza [XcodeGen](https://github.com/yonaskolb/XcodeGen) para generar el proyecto Xcode a partir de `project.yml`.

```bash
xcodegen generate
xcodebuild -project VetECGAnalyzer.xcodeproj -scheme VetECGAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

En Codemagic, conectar este repositorio y ejecutar el workflow `ios-simulator` definido en `codemagic.yaml`. Para instalación física y TestFlight, configurar firma y credenciales de Apple Developer por separado; no hay claves privadas en este repositorio.

## Consideraciones geométricas
El nivel horizontal ayuda al fotografiar papel situado sobre una mesa horizontal, pero no garantiza perpendicularidad si el papel está inclinado. El análisis definitivo requiere evaluación de perspectiva y calibración local.

## Privacidad
Procesamiento local por defecto. No subir imágenes identificativas de pacientes al repositorio público.


## Decisions 25–32 — capture, longitudinal review, scientific export (approved)
These are **approved specifications, not claims of implemented functionality**.

25. Guided camera may automatically capture after the iPhone is level and the image is in focus; auto-capture must be independently switchable off. Level alone does not ensure optical perpendicularity to tilted paper.
26. Detect low sharpness / blur before ECG analysis and recommend retaking an inadequate photo; retain manual override.
27. Detect paper grid calibration automatically **and** support manual 5 mm horizontal / vertical calibration; display both estimates and discrepancies. Do not silently overwrite manual calibration.
28. Compare current and earlier ECG recordings of the same patient, including aligned overlay of traces with explicit sampling speed, gain and lead normalization.
29. Support long recordings with horizontal navigation and user-defined analysis segments; process image tiles/segments to limit memory.
30. Show candidate abnormalities on the trace using colored labels and in a synchronized finding list; colors are informational and findings remain editable.
31. Export CSV and JSON with trace samples, lead, time, voltage, quality indicators, calibration parameters and annotation provenance. WFDB import/export is a later-stage objective; check interoperability and compliance.
32. Provide an offline library of dog and cat example ECGs with appropriate rights, verified labels and clear separation from real patient studies.

## Clinical and engineering constraints
- Treat rhythm interpretation as **suggestions** until validated against clinician-annotated veterinary ECGs; show signal-quality warnings and uncertain segments.
- Preserve original images and immutable raw traces; maintain a separate edit history (including undo/redo).
- Store patient studies locally by default. Display name or identifier optional, date and tags, with multiple images/leads per study.
- English is the initial UI language. A small EN/ES selector stores the choice persistently on device.
- Preview release should prioritize accurate image geometry, perspective correction, trace color sampling, editable calibration and quality feedback before advanced rhythm recognition.
- Current SwiftUI extractor is experimental and does **not** implement decisions 25–32 yet.


## Decisions 33–40 — beat-level analysis and teaching (approved)
**Approved requirements; not yet implemented or clinically validated.**

33. Classify each beat automatically and manually, with grouping by similar morphologies. Maintain transparent, editable labels (normal/supraventricular/ventricular/indeterminate) and preserve uncertainty where morphology cannot distinguish origin.
34. Analyze HR and RR variability with mean/range, SDNN and RMSSD, an RR tachogram and explicit artifact/ectopy exclusion. Display numbers of included/excluded beats and distinguish NN-only metrics from raw RR variability. Insufficient clean data should produce "not calculable".
35. Interactive Poincaré plot RR(n) versus RR(n+1); selecting a point highlights the exact two consecutive RR intervals and corresponding complexes on the original ECG. Clearly distinguish excluded or uncertain RR pairs.
36. Per-beat ST displacement measurements relative to a user-confirmable isoelectric reference, with editable fiducial markers. Show methodological limitations of low-quality images and unstable baseline.
37. Measure **QT only** in the initial version, with manually editable onset of QRS and end of T. **Do not calculate or display automatic QTc**.
38. Compare QRS morphology with representative (template) normal and ectopic beats, align and superimpose complexes, and quantify differences only after valid baseline, polarity, voltage scaling and alignment. Preserve source lead.
39. Render reconstructed ECG on calibrated digital ECG paper at chosen 25/50 mm/s and 5/10/20 mm/mV; show raw vs processed/filtered waveform and export annotated PNG/PDF with calibration metadata.
40. Separate library of rights-cleared canine and feline annotated ECG examples and interactive interpretation exercises from the clinical patient study database.

## Implementation and safety notes for phase 2
- Every derived quantity links back to image, lead, time, calibration, algorithm version, source fiducial points and manual corrections.
- Artifact-excluded samples remain visible but not counted in selected statistics. Flag signals with inconsistent scale or possible perspective distortion.
- Multiple beats can belong to one morphology group; group assignment is editable and should not be equated automatically with diagnosis.
- Store student/example data separately from confidential patient data, all on-device by default.
- All current rhythm detection is a **prototype**. Do not label rhythm classes as clinical conclusions without veterinary annotated validation datasets and performance metrics.

## Decisions 41–48 — detailed rhythm reasoning (approved)
**Approved specification, not implemented or clinically validated.**

41. Detect and classify P waves for individual beats (presence, duration, amplitude, polarity, morphology), establish P–QRS relationships, and search for non-conducted P waves. Label doubtful P waves and allow manually adding/moving/removing fiducial markers.
42. Provide an interactive P–QRS event timeline, identifying atrial events and ventricular events separately; analyze possible AV conduction disturbances with qualified findings, including candidate AV block patterns.
43. Identify ventricular premature beats and report count, burden, coupling intervals, compensatory pause where assessable, morphology groups, bigeminy, trigeminy, couplets and runs. Do not equate any wide QRS automatically with ventricular origin; allow supraventricular aberrancy and artifact uncertainty.
44. Measure P and QRS widths by available lead and display the global summary as well as which lead(s) contributed; do not aggregate non-synchronized recordings as if simultaneous.
45. For suspected atrial fibrillation show supporting criteria (RR irregularity, lack of consistently identifiable organized P activity, alternative rhythms and quality limits); permit the clinician to confirm, reject or mark uncertain.
46. Detect QRS-voltage abnormalities with configurable canine/feline reference criteria and lead-specific amplitudes; suppress or flag interpretations when calibration, baseline or electrode lead identification is unreliable.
47. Allow time-anchored annotations, categories/tags and free-text clinical notes, including selected notes in the structured report; retain changes and provenance.
48. Output a structured editable interpretation listing rhythm, heart rate, available electrical axis, measurements, abnormal findings and quality/uncertainty statements. Distinguish machine-generated suggestions from clinician-confirmed observations and include the reviewed image/tracing.

## Technical safeguards for 41–48
- P–QRS timeline must account for P waves buried in T or QRS and for uncertain atrial activation; possible AV block is not assumed solely from pauses.
- Ventricular ectopy algorithms must distinguish detection of premature complexes from origin classification, track sensitivity/precision against veterinary expert labels and avoid overclaiming.
- Measurements and their source leads must retain pixel-level provenance, confidence, the calibration version and whether fiducials were automatic or corrected by the reviewer.
- The interface should include explicit "unable to assess" rather than fabricated values when a region is illegible.
- All localization remains default English with persistent manual EN/ES choice.
- Work on calibration, perspective correction and extraction reliability before enabling diagnostic interpretations in TestFlight.

## Decisions 49–56 — trace quality, measurements and clinical review (approved)

**Approved requirements; these additions are NOT implemented or clinically validated in the current iOS prototype.**

49. Automatically identify suspected motion, muscle, baseline, electrode and digitization artifacts; show candidate regions and allow manual review/exclusion, **always retaining immutable original photograph and signal**. Excluded spans stay visible and remain documented.
50. Allow analysis of usable segments even when image/signal quality is insufficient elsewhere; disable only unreliable measurements and report specific reasons. Do not silently substitute guessed values.
51. Include manual precise measurement tools with zoom/magnifier, adjustable fiducials/cursors and fine-step controls for time and voltage and PR, P, QRS, QT, ST and individual wave amplitudes. Keep coordinates anchored to original image and calibration.
52. Compare automatic versus manual measurements per interval/beat, show differences in native units and optionally percentage, allow reviewer to confirm final value and preserve append-only edit/review history with timestamps, provenance and algorithm version.
53. Measure positive and negative P/QRS/T amplitudes lead by lead, including Q, R and S extrema and signed/algebraic QRS net deflection for frontal-axis calculation. Preserve each lead's calibration and never infer reliable axis from insufficient or inconsistently identified leads.
54. Flag possible electrode reversal, mislabelled lead or derivation mismatch using internal lead-coherence checks (e.g. Einthoven where simultaneously recorded); enable reviewer to relabel without altering or overwriting the original pixels. Report that electrode reversal detection is suggestive, not definitive.
55. Offer configurable filters (baseline wander, high-frequency noise and mains interference as appropriate), with visual raw/filtered comparison, recorded filter settings and explicit warnings that excessive filtering may alter morphology, ST segment, amplitudes and durations; clinical measurements prefer unfiltered or validated processing paths.
56. Require review of measurements, doubtful segments and findings before a clinical report is finalized; permit optional clinician name/identifier and signature. Clearly identify draft/unreviewed vs clinician-reviewed reports. Maintain local provenance and a history of corrections.

### Engineering requirements from decisions 49–56
- Model raw images and original extracted traces as immutable; version processed signals, calibrations, edits and derived measurements separately.
- Associate every measurement with lead, source fiducials, valid/invalid status, confidence/quality reason and user confirmation.
- Do not use manual confirmation as a proxy for diagnostic accuracy; rule-based rhythm suggestions require independent validation with annotated canine and feline ECGs.
- Include automated tests for calibration, trace masking, quality gating, artifact exclusion, edit history and lead reassignment when these features are developed.
- Preserve English as initial locale and persistent EN/ES selector. QT only, without automatic QTc in the initial release.

## Decisions 57–64 — image review, protection, study history and validation (approved)
**Requirements accepted; implementation/clinical validation pending.**

57. Offer crop, rotation, four-corner perspective correction and before/after comparison. Always retain original image, transformation parameters and corrected derivative.
58. Present independent automatic vs manual calibration estimates (horizontal and vertical), percentage discrepancies and a request to review inconsistent values; clinician chooses the calibration used. Preserve both estimates and choice in provenance.
59. Maintain complete version history of each ECG analysis (annotations, parameters, findings and clinician edits) with ability to restore earlier versions without deleting originals or audit history.
60. Optional Face ID / device passcode gate for opening patient studies, protected local storage and controlled share/export actions. Use iOS LocalAuthentication, Data Protection and appropriately scoped Files export; do not put credentials in the repository.
61. **Only manual export of each individual study as a backup**, as explicitly selected. Do not silently add bulk backup or iCloud sync. Provide clear reminder that app deletion/device loss could destroy unexported local studies.
62. PDF reports include original image, calibrated/digitized ECG, annotations, measured values, chosen calibration, trace quality and editable interpretation; explicitly distinguish unreviewed from clinician-confirmed observations.
63. Organize ECG examinations by patient record with all linked studies, dates, species, breed, age, weight and optional name/ID, without presuming an automatic longitudinal graph.
64. Add a dedicated validation mode for annotated genuine veterinary ECGs: compare automatic/manual reference measurements; compute absolute/relative errors, detection sensitivity and positive predictive value (precision), and export anonymized validation results. Define event matching tolerance, denominators, and train/test isolation. Never conflate validation datasets with clinical patient charts.

### Engineering sequencing and requirements (57–64)
- First obtain successful Codemagic iOS build; current project is a prototype and build success is not confirmed here.
- Then implement image normalization and geometric transformations with reversible provenance, digital paper grid calibration with 5 mm X/Y independent cursors, and trace overlay.
- Build local Patient → Study → Image/Lead → Analysis Version model; append-only revisions and atomic save/restore.
- Prototype Face ID optional guard with fallback to device passcode and verify supported device behavior.
- Add single-study export with optional anonymization and explicit data sharing confirmation.
- Implement measurement-validation harness with synthetic test traces followed by expert-annotated canine/feline ECG, ensuring no claim of clinical validation until measured.
- Respect all earlier requirements (1–56), English default with stored EN/ES preference, and QT-only (no automatic QTc in initial release).

## Decisions 65–72 — complex imports and workspaces (approved)
**Approved requirements; not yet implemented or clinically validated.**

65. Import multipage ECG PDFs using PDFKit, with per-page thumbnail/navigation, crop/region selection and lead assignment. Render pages at sufficient resolution for trace extraction, retaining original PDF and page/region provenance. Handle password-protected or corrupted documents with explicit errors; do not assume embedded PDF text is the ECG signal.
66. Multiple strips of the same lead may be analyzed individually or combined **only with demonstrated temporal continuity** (known acquisition time, sequence and overlap). Never fabricate missing time or claim continuous RR series from unrelated strips.
67. Identify I, II, III, aVR, aVL and aVF regions automatically when possible, and allow complete manual reassignment; show each lead in a separate panel and maintain source-image coordinates. Do not assume printed row/column order or simultaneity.
68. When legible, use OCR of printed paper speed and gain labels to *suggest* acquisition settings (25/50 mm/s, 5/10/20 mm/mV). Preserve confidence and let user review; **do not silently treat OCR as reliable or replace physical 5 mm calibration**.
69. Select representative beats automatically or manually and create editable templates per morphology class; normalize alignment and signal units before averaging or comparison, preserving individual beats.
70. Provide a measurement-only workflow without automatic diagnostic conclusions, a guided manual measurement workflow, and a complete rhythm-interpretation workflow; clearly separate confirmed measurements from unvalidated suggested diagnoses.
71. Detect and mask handwritten annotations/text/artifacts where feasible and permit user-drawn exclusion regions, retaining unmodified original image and reversible masks. Warn if masks overlap potentially real waveform.
72. Allow full-screen ECG viewing and editing in portrait and landscape, adapted touch controls, magnification and panning, without distorting paper calibration or losing annotation coordinates.

### Constraints and implementation order
- Keep previous decisions 1–64 binding; default UI language English with persistent EN/ES choice and no automatic QTc in the initial release.
- Build/import pipeline: image/PDF → original immutable source → page/region geometry → calibration → signal reconstruction → manual confirmation → measurements/optional interpretation.
- For six-lead axis calculations or simultaneous comparisons, synchronize only if capture configuration or timing can be demonstrated.
- OCR must display detected values and confidence for manual verification, not silently override calibrated settings.
- Next implementation milestone: validate a green Codemagic iOS build, then create PDFKit importer, magnifier-based 5 mm X/Y calibration, cropping/perspective adjustment and image-vs-extracted-trace overlay. Clinical analysis remains experimental.

## Decisions 73–80 — resolution, waveform morphology, RR, provenance (approved)

**These are approved product requirements, not implemented or clinically validated features.**

73. For low-resolution source images, display a resolution/precision warning and **allow the user to continue**. Retain the warning in the analysis record. Do not silently improve or invent missing waveform details; existing individual-measurement reliability rules (decision 50) still apply.
74. Permit zoomed/multiple photos of different regions of the same ECG and associate them to **one study**. Record source region and image; never claim overlapping images form a temporally continuous recording without proof.
75. Recognize positive, negative and biphasic/complex T-wave morphologies where measurable, with manual cursors for onset, peak(s) and end; mark uncertain boundaries.
76. Identify complex QRS morphologies with multiple R/R′ and S/S′ deflections, allow editing of each point, and preserve special morphology descriptors. Do not overinterpret morphology as arrhythmia origin.
77. Analyze ventricular regularity using RR interval series, descriptive statistics and a histogram; selecting unusual RR intervals highlights the corresponding beats in the ECG. Preserve exclusions and provenance.
78. Provide a **global quality indicator** for an ECG (not an automatically presented regional quality map). Keep per-measurement validity gating already defined in decision 50.
79. Allow the clinician to manually adjust an isoelectric baseline **per lead**, storing reference and revisions; do not assume one shared baseline for all leads.
80. Store the analyzer/algorithm version for each result and allow reanalysis with a newer version **without overwriting previous analyses**, preserving all revisions and source images.

### Implementation safeguards for decisions 73–80
- Baseline editing, complex QRS/T annotations and manual measurement changes must use image-anchored coordinates, calibrated units and undo/redo history.
- If the user proceeds despite low resolution, show which values remain unassessable rather than manufacturing precision.
- Multiple regions/photographs from one study should retain source linkage even if spatial stitching is not possible.
- Histograms and RR metrics must distinguish all intervals vs selected valid intervals; do not display NN-based HRV measures if event classification is uncertain.
- Maintain decisions 1–72, including English default with stored EN/ES choice, QT without automatic QTc in the initial version, export of studies one by one, and review before finalized reporting.
- Focus the next development cycle on a verified Codemagic iOS build followed by image geometry, magnifier calibration, reliable trace extraction, interactive annotations and study persistence.

## Decisions 81–88 — background, small signals, longitudinal review and home (approved)
**Approved requirements; these additions are not yet implemented or clinically validated.**

81. Support variable paper/background colors using user-selected background samples and automated separation of background, grid and trace. Preserve source RGB values and mask provenance; offer user correction for low contrast or monochrome prints.
82. For low-amplitude waves offer independent vertical display zoom, contrast enhancement and visual gain adjustment; **never alter amplitude values used for measurements** without explicit calibrated transformation and clear indication.
83. Detect possible P waves embedded in T waves by comparing T morphology across beats and marking suspect regions; request manual review, never infer that a P wave is actually present without supporting evidence.
84. Allow paired side-by-side and overlay comparison of two ECG studies from the same patient; match lead identity, time base, sampling and voltage scale while preserving original records and transformations.
85. Permit clinician-entered reference heart rate alongside automatically measured heart rate. Preserve both, their methods, units, timestamps and any discrepancies; reference is not automatically considered ground truth.
86. Reports must include the complete ECG and selected enlarged excerpts showing important findings, with annotations, correct derivation ID, scale, and a link/provenance to the original source.
87. Keep original full-resolution photos and optimized viewing derivatives; provide local storage-space warnings, avoid deleting source images automatically, and allow explicit user-controlled cache cleanup without destroying originals.
88. Home screen quick actions: New ECG, patient/history, teaching library and Resume pending analyses; save drafts atomically, distinguish draft from clinician-reviewed report.

### Implementation priorities / consistency
- Keep the 80 earlier decisions, particularly quality indicator global (78), manual adjustable baseline per lead (79), individual study backup only (61), and QT only without automatic QTc in initial release (37).
- Build a reusable color-mask engine that can distinguish trace, background and ECG grid rather than equating dark pixels with waveform.
- Record display-only gain/contrast settings separately from physical signal amplitudes; clearly label magnification.
- For longitudinal overlays retain calibration and any alignment transformation; flag unmatched leads or unknown timing.
- The current SwiftUI code in the repository is an experimental prototype. App Store Connect and Codemagic setup has been discussed, but successful compilation has not been confirmed in this conversation.

## Decisions 89–96 — precision timelines and editing tools (approved)
**Confirmed requirements. These eight functions are planned; they are not yet fully implemented or validated in the current SwiftUI prototype.**

89. Manually define and save multiple independent analysis segments with adjustable start/end cursors, preserving time offsets, lead/source image and segment naming. Do not equate unrelated strips to a continuous recording.
90. Calculate and display atrial rate (when P events are identifiable) and ventricular rate independently, with synchronized event timelines for P waves and QRS and explicit limits when atrial activity is uncertain.
91. Identify prolonged ventricular RR pauses, measure duration and inspect underlying P activity; present possible pause mechanisms as *hypotheses* with uncertainty rather than definitive diagnoses.
92. Detect and group changing QRS morphologies and show their temporal distribution, linked to original beats and clinician-editable classes. Retain the full original signal.
93. Correct trace extraction by both drawing a substitute trace manually and moving selected trace points; permit deletion/masking of mis-traced sections, undo/redo, and append-only correction history without touching source pixels.
94. Suggest automatic cross-lead alignment only when temporal relationships are supported; enable manual shift with displayed offset and never presume synchrony from visual proximity or printed arrangement.
95. Detect ambiguity where waveform pixels overlap text or dark grid lines; offer candidate trace trajectories, mark uncertainty and require user confirmation for any ambiguous reconstruction used in measurements.
96. Show calibrated values and pixel coordinates for manually placed fiducial markers; provide single-pixel fine stepping, show impact on interval/amplitude measurements and indicate source-image resolution limits.

### Technical invariants and phased delivery
- Preserve decisions 1–88, default English with persistent EN/ES selection, QT only (no automatic QTc in initial release), per-lead editable baseline, original unmodified ECG and export of individual studies.
- Segment selection, atrial/QRS markers, morphology class changes and synchronization edits must persist with the selected study and analysis version.
- Display uncertainty or “not assessable” when P activity, QRS morphology or lead timing cannot be determined reliably.
- Proposed implementation order: verified green Codemagic build; photographic/PDF geometry and calibration; signal extraction with editable paths; on-device study persistence; interval and event tracking; then diagnostic rules with independent veterinary validation.

## TestFlight deployment (configured in codemagic.yaml)
- The existing `ios-simulator` CI workflow remains available.
- The new `ios-testflight` workflow uses the user's existing Codemagic App Store Connect integration **Codemagic AJC Player** and explicit Bundle ID `com.airsoto.VetECGAnalyzer`.
- XcodeGen creates the project; the Codemagic script assigns a numeric build number, applies the **App Store** provisioning profile and Apple Distribution certificate, archives the IPA and uploads it to App Store Connect.
- No private keys, provisioning profiles, or passwords are committed.
- In Codemagic → Code signing identities, confirm an existing Apple Distribution certificate with private key and an App Store provisioning profile matching `com.airsoto.VetECGAnalyzer`. If missing, fetch or create the profile for this App ID; avoid generating another distribution certificate when the account already has three.
- Choose `ios-testflight` on branch `main`, then manually click **Start new build**. Creating YAML does not start a build.
- The upload is configured **not** to automatically submit for external TestFlight beta review or public App Store review; configure internal testers in App Store Connect after Apple has processed the upload.
- A 1024×1024 App Store icon is committed in the asset catalog; before release verify its final artwork, store metadata, camera permissions, privacy declarations and actual clinical capabilities.
- A green simulator workflow does not validate real-device camera behavior, code signing, or clinical signal analysis.

## Offline iPhone editor — integration status (24 Dec 2026)

The iPhone home screen is `ECGWebRootView()`. The full guided manual ECG annotation editor v9 is bundled in `VetECGAnalyzer/ECGWebUI.html` and displayed through `WKWebView.loadFileURL`; it is **not** fetched from a website. XcodeGen explicitly copies the HTML resource into the app. The earlier experimental `ContentView` remains in the source tree for reference but is not the launch screen.

- **Guided editing:** image import, horizontal 5 mm calibration, enlarged complex selection, editable P/QRS/T/VPC templates, saved template duplication, ST and axis reference calculations and manual rhythm notes. These are *manual/experimental measurement aids*, not validated automated diagnoses.
- **Language:** English by default. The HTML EN/ES switch is persisted on-device and synchronizes labels for the native Photos/Camera controls.
- **iPhone input:** the native Photos picker and camera pass a normalized ECG photo to the web editor. The image is capped at 5000 pixels on its longest side to bound memory without unnecessarily losing grid detail.
- **Local history/favorites:** a native `ECGStudyArchive` stores individual JSON study snapshots and a metadata index in the app's Application Support directory. No developer server or automatic upload. The app deliberately excludes that folder from automatic device backups, so users must manually export important cases.
- **Exports:** annotated PNG, measurements JSON and report PDF are shared with the native iOS share sheet on an explicit user action.
- **Menu:** the three-bar menu in the editor provides History, Favorites and an ECG Theory placeholder; the theory material is not yet populated.
- **Icon:** 1024×1024 `Vet ECG` icon with enlarged text is in `Assets.xcassets/AppIcon.appiconset/AppIcon.png`.
- **CI:** simulator and TestFlight workflows verify the offline HTML source; the signed IPA is checked for its embedded `ECGWebUI.html` resource.
- **Next validation:** run Codemagic `ios-simulator`, then `ios-testflight`, and test gallery/camera permissions, single and multi-lead touch editing, local save/restore/favorite/delete and the iOS PDF share sheet on a real iPhone. No iOS build or clinical accuracy validation has been claimed for this integration yet.
