# Automatic ECG recognition — engineering research (25 December 2026)

**Status:** research and implementation plan only. No diagnostic model or automatic ECG interpretation is approved for clinical release.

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
