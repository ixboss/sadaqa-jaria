# DESIGN.md — Sadaqa Jaria Visual & Surface Contract

Canonical visual tokens and platform surface rules for native iOS/Android and shared UI surfaces.

## Color Palette

| Role | Dark Mode | Light Mode | Contrast / Notes |
| :--- | :--- | :--- | :--- |
| Deep Forest Emerald (Canvas) | `#0C1813` | `#F7F4EC` (Warm Paper) | Matte solid reading surface; zero glass on content. |
| Deep Forest Emerald (Surface) | `#13241C` | `#EFECE2` | Elevated cards, sheets, and grouped sections. |
| Soft Emerald Accent | `#A7E8B5` | `#165E3B` | Active indicators, progress rings, subtle highlights. |
| Warm Muted Gold (Primary Accent) | `#D4B56A` | `#85651E` | WCAG AA >= 4.8:1 against respective canvas/surface. |
| Primary Ink | `#F2F4F1` | `#122019` | High-legibility Quranic & UI typography. |
| Secondary Ink | `#9FB3A8` | `#4C5E54` | Metadata, timestamps, secondary captions. |

## Typography & Numerals

- **Prayer & Widget Clock**: Unified 12-hour `h:mm AM/PM` with Western ASCII digits (`123`) by default, plus optional `use_arabic_indic_digits` toggle (`١٢٣`).
- **Mushaf Script**: Madinah 15-line QPC1 glyph plates on matte canvas (`#0C1813` dark / `#F7F4EC` warm paper).

## Navigation & Control Layer

- **Liquid Glass Rule**: Control layer ONLY — never glass-on-glass; reading content always sits on matte solid surfaces.
- **iOS 26+**: Native SwiftUI `TabView` with system Liquid Glass tab bar and floating controls.
- **iOS 18 Fallback**: Custom Metal Refractive Glass Lens (`MTKView` / shader lens) for tab bar and floating HUD controls when native iOS 26 Liquid Glass is unavailable.
- **Motion & Haptics**: Crisp spring curves on tab transitions and tasbih counter taps; respect `Reduce Motion` and `Reduce Transparency` accessibility settings.
