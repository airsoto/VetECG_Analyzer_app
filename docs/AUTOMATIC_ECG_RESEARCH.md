# Automatic ECG recognition — engineering research (25 December 2026)

**Status (25 Dec 2026):** experimental offline image-to-waveform and P/QRS/T proposal module has now been implemented in `VetECGAnalyzer/ECGAutoRecognizer.js` and connected to the active iPhone editor. **It is NOT clinically validated and does NOT diagnose rhythms**. This fulfills an initial Gate A proof of concept and a limited technical portion of Gates B/C. Independent validation and robust multi-morphology / missing P detection remain pending.

### Guided, separated detection workflow (25 December 2026)

The iPhone editor now displays one visible next-step instruction immediately above the ECG, with EN/ES text and a primary button:

1. Import an ECG image.
2. Calibrate 5 mm manually using two points. Two-finger pinch zoom is supported in the ECG viewer without performing annotation gestures.
3. Select the lead-II strip; do not include other leads.
4. Optionally select the waveform ink colour.
5. Press **Detect signal**. The app scans the pixels in small, animation-frame-yielding batches. **Flashing turquoise light points** and a scan cursor follow the progress along the selected image region. The animation is tied to actual processed columns, not a fake timer. Reduced-motion mode disables the flashing animation.
6. Review the reconstructed turquoise trace. Correct it or press **Confirm signal**. No wave delineation is run until this explicit confirmation.
7. Press **Detect P/QRS/T**. The app proposes P, QRS and T bounds, with editable fiducials. Optional manually selected P–QRS–T reference may refine only existing wave boundaries.
8. Correct and **Confirm waves**. Review provisional duration/heart-rate results.

This separation prevents the app from treating incorrectly digitized ink as already delineated P/QRS/T waves. The existing fully manual template editor remains available. The scanning overlay is a progress visualization, not a quality certificate. The prototype remains clinically unvalidated.

### Experimental interface implemented
- After importing a photograph and calibrating horizontal 5 mm, tap **Auto** on the floating iPhone toolbar and draw a box around the entire lead-II strip.
- The module reconstructs the complete ink trace locally with color-contrast scoring and a Viterbi-style minimum-cost continuous path. It overlays a thin turquoise trace.
- It proposes colored P onset/peak/offset, QRS onset/peak/offset and T onset/peak/offset on the digitized trace, without making a rhythm diagnosis.
- **Trace** mode allows dragging the reconstructed signal where it diverges from original ink. **Waves** mode allows dragging proposed fiducial coordinates, and **Redetect** regenerates tentative wave boundaries.
- An optional manually confirmed P–QRS–T reference can refine **existing** wave boundaries in highly similar beats (normalized correlation), without inventing an absent P/T wave.
- The automatic overlays are saved and restored with the local study archive; the manual editor is preserved.
- Reproducible unit-like synthetic tests are in `scripts/test_ecg_auto_recognition.js` (three controlled cases). These are **smoke checks only**, not accuracy evidence on veterinary ECGs.

### Known limitations
- The pixel scanner is optimized for dark ink on a light, sometimes red-grid background. Colored ink, faint photocopies, intersecting traces, severe perspective, dense high-rate ECGs, artifacts and layout variations may fail.
- Quality score measures apparent dark-pixel tracking, **not** clinician-confirmed signal quality; a high score can still follow an incorrect ink path.
- Non-conducted P waves, atrial fibrillation, frequent ectopy, flutter and real feline high-rate ECGs are **not reliably classified**. P candidates can be missed or falsely proposed.
- Onset and offset rules are heuristics, not validated wavelet delineation. **Do not use the proposed intervals/ST or rhythm diagnosis clinically** without expert review.
- This module uses independently written JavaScript rather than incorporating GPL source from PhysioZoo/ECGdeli.


## Key architecture decision

The input is a **photograph or scan of a canine/feline paper ECG**, not an already-digitized signal.
Separate digitization from signal analysis:

1. Image capture, perspective/rotation correction and acquisition-quality assessment.
2. Select lead II, or manually identify leads if 3/6 are present.
3. Calibration from a user-marked **horizontal 5 mm** grid interval. Speed 25/50 mm/s, gain 5/10/20 mm/mV. Vertical scaling can only be inferred when image pixels preserve square grid geometry.
4. Remove red/pink grid and normalize background; segment ECG ink. Reconstruct the waveform with dynamic programming / path tracking, preserving steep QRS deflections; indicate missing samples and uncertainty. Overlay reconstruction on original for approval.
5. Detect R/QRS candidates and calculate RR, heart rate and regularity, with species-adapted parameters and manual peak correction.
6. Only after independent veterinary validation: delineate P/QRS/T onset, peak and offset, PR/QRS/QT/ST; identify candidate ectopy, AV-conduction abnormalities and rhythm patterns. Report uncertainties; do not infer diagnoses solely from shape templates.
7. For 3/6 lead layouts: analyze intervals from II by default; measure independent QRS morphology and net amplitudes for axis. Do **not** assume leads are simultaneous.

## Reviewed open-source references

- [PhysioZoo](https://github.com/physiozoo/physiozoo) and [documentation](https://docs.physiozoo.com/en/stable/sections/tutorials/peakdetection.html): R-peak detection and mammalian HRV (dog, rabbit, mouse); curated dog R annotations. **GPL-3.0**; do not incorporate source in a closed commercial app without a licensing review. Its published F1 >98% concerns **digitized mammalian ECG R-peak detection**, not photographic veterinary ECG analysis. No comparable public feline validation found.
- [ECG-Digitiser](https://github.com/felixkrones/ECG-Digitiser): image-to-time-series digitization winner (2024); Hough / nnU-Net / mask vectorization. **BSD-2-Clause** source license, but pretrained weights and dependencies require separate review. Python models and human 12-lead page assumptions are not drop-in iOS functionality.
- [ECG-Screen-Extractor](https://github.com/M-Stasiak/ECG-Screen-Extractor): classical computer vision + Viterbi/dynamic-programming waveform reconstruction, **MIT** license; methodology portable to Swift or JavaScript; human layout assumptions require adaptation.
- [NeuroKit2](https://github.com/neuropsychology/NeuroKit): R detection and P/QRS/T delineation (including wavelet options), **MIT** license; Python algorithms require porting and canine/feline validation.
- [ECGdeli](https://github.com/KIT-IBT/ECGdeli): P/QRS/T fiducials and multi-lead delineation, MATLAB, **GPL-3.0**; research reference rather than a directly embedded library.
- [ECG-Image-Kit](https://github.com/alphanumericslab/ecg-image-kit) and [PhysioNet 2024](https://moody-challenge.physionet.org/2024/): synthetic artifact generation, digitization evaluation; human recordings primarily.

## VetECG Analyzer code review

- `VetECGAnalyzer/ECGCore.swift`: experimental color-nearest-path pixel extractor, fixed middle-of-image baseline, fixed peak threshold and refractory time. This is **not** robust digitization or validated rhythm analysis; in particular a fixed middle-row baseline risks false voltage/ST values.
- `VetECGAnalyzer/ECGWebUI.html`: active offline WebKit manual-template workflow. Calculations summarize manually placed fiducials and labels; current analysis is not the independent automatic recognition requested.
- `VetECGAnalyzer/ECGWebRootView.swift`: provides native Photos/camera, iOS share sheet and private local study persistence.

**Do not claim auto-detection exists in the App Store description until it has been implemented and validated.**

## Suggested incremental release gates

**Gate A — trace extraction (technical proof of concept):** For a manually selected lead-II region, reconstruct a single time-voltage waveform; overlay it on the ECG photograph; permit color selection and manual corrections; show a **signal-quality status**. Reject unreliable photographs rather than invent a continuous trace. Keep the existing manual editor as fallback.

**Gate B — R peaks, RR and heart rate:** Run a configurable, polarity-aware detector, with dog and cat-specific parameter presets. Show candidates visually and allow addition/deletion; distinguish irregularity from an identified arrhythmia. Validate sensitivity, PPV/F1, RR MAE and BPM bias on independent annotations.

**Gate C — P/QRS/T intervals:** Independently establish correct onsets and offsets against annotated veterinarian measurements before enabling automated PR, QRS, QT, P, T or ST results. Mark missing waves as uncertain; ensure ST uses a genuine isoelectric reference, not image center.

**Gate D — clinical rhythms and multi-lead analysis:** Validate regular sinus rhythm, sinus arrhythmia, ectopic beats, fibrillation/flutter, AV block and intraventricular blocks using adjudicated disease-specific canine/feline cases. Axis calculations require genuine net QRS deflections from identified leads.

## Validation / test data

- PhysioZoo dog NSR database has gold-standard R peaks but **not** broad veterinary arrhythmia morphologies and not printed-image ground truth.
- For canine and feline morphology/arrhythmia validation, obtain authorized, anonymized original ECGs and expert-reviewed per-beat labels. Build a paired dataset (original waveform when available, printed/photo image, fiducial coordinates, rhythm diagnosis, species, calibration).
- Separate training / optimization patients from external test patients; stratify by dog/cat, heart rate, rhythm, paper speed, image origin, grid/color and quality.
- Report failure rate and confidence/quality flags, not only successes. Require clinical review for all experimental findings.

## Proposed iPhone implementation

Keep the offline app. Prototype image extraction locally in JavaScript for fast UI iteration; port core image processing to Swift / Accelerate / Vision if needed for memory and performance. A future Core ML model may improve color segmentation, but it should be optional and require representative veterinary training data.

No external image upload or required cloud API. Preserve the existing guided 5-mm calibration, draggable templates and local-history functionality.
