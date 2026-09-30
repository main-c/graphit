# Design System Strategy: The Cinematic Collector

## 1. Overview & Creative North Star
The "Cinematic Collector" is the Creative North Star for this design system. We are moving away from the "utility tool" aesthetic and toward a "digital vault" experience. Inspired by high-end streaming platforms like YouTube Music and Spotify, this system prioritizes content as art. 

We break the "template" look by utilizing **Intentional Asymmetry** and **Tonal Depth**. By avoiding rigid grids in favor of overlapping elements and varying container heights, we create a sense of movement. The goal is to make the user feel like they aren't just "downloading files," but curating a premium media library.

---

## 2. Colors: The Depth of Noir
This system utilizes a "Dark-First" philosophy where the absence of light defines the structure.

### The "No-Line" Rule
**Explicit Instruction:** Designers are prohibited from using 1px solid borders to define sections. Boundaries must be created through background color shifts or tonal transitions. Use `surface_container_low` against `surface` to create a section; never draw a line to separate them.

### Surface Hierarchy & Nesting
We treat the UI as a series of physical layers. Hierarchy is achieved through the "stacking" of `surface_container` tokens:
*   **Base:** `surface_dim` (#131313) for the main application background.
*   **Sections:** `surface_container_low` (#1C1B1B) for large content areas.
*   **Cards/Elements:** `surface_container_high` (#2A2A2A) for interactive objects.
*   **Floating Elements:** `surface_bright` (#3A3939) with Glassmorphism.

### The "Glass & Gradient" Rule
To elevate beyond flat design, floating panels (modals, player controls) must use **Glassmorphism**. Apply `surface_container_highest` at 60% opacity with a `20px` backdrop-blur. 
*   **Signature Textures:** Use subtle linear gradients for primary actions. A transition from `primary` (#FFB3AD) to `primary_container` (#FF5450) at a 135° angle provides a "glow" that flat hex codes cannot replicate.

---

## 3. Typography: Editorial Authority
We use a high-contrast scale to separate "Management" from "Content."

*   **Display & Headlines:** Use **Plus Jakarta Sans**. These should be bold and tight-letterspaced to feel authoritative and modern.
*   **Body & Labels:** Use **Inter**. These provide maximum legibility for file paths, sizes, and metadata.
*   **The Contrast Play:** Pair a `display-sm` headline (Bold) with a `label-sm` (Regular, 60% opacity) to create an editorial feel that guides the eye immediately to the most important information.

---

## 4. Elevation & Depth: Tonal Layering
Traditional shadows are often "dirty" in dark modes. Here, we use light to define height.

*   **The Layering Principle:** Place a `surface_container_lowest` element on top of a `surface_container_low` background to create a "sunken" effect for input fields. Place a `surface_container_highest` on `surface` to create "lift."
*   **Ambient Shadows:** If an element must float (e.g., a context menu), use a shadow with a `40px` blur, 8% opacity, using the `primary` color (#FFB3AD) as the shadow tint. This mimics the "glow" of a screen.
*   **The "Ghost Border" Fallback:** If accessibility requires a stroke, use `outline_variant` at **15% opacity**. It should be felt, not seen.

---

## 5. Components: Precision Primitives

### Buttons
*   **Primary:** Rounded `xl` (1.5rem). Gradient fill (Primary to Primary Container). White text.
*   **Secondary:** `surface_container_highest` fill. No border.
*   **Tertiary:** Ghost style. No fill, no border, `primary` text color.

### Input Fields
*   **Styling:** Forgo the bottom line. Use `surface_container_lowest` with a `md` (0.75rem) corner radius.
*   **State:** On focus, the `outline` color should glow at 30% opacity using a `4px` outer blur.

### Cards & Lists
*   **The Divider Ban:** Never use horizontal lines between list items. Use `16px` of vertical whitespace or a subtle hover state shift to `surface_container_high`.
*   **Media Cards:** Use `xl` (1.5rem) corner radius. Imagery should have a subtle inner-glow (1px inset white at 10%) to "pop" against the dark background.

### Custom Component: The Progress Orbit
Since this is a download manager, use a custom **Circular Progress Glow**. Instead of a flat bar, use a `secondary` (Amber) stroke with a blurred "drop shadow" of the same color to indicate active data transfer.

---

## 6. Do’s and Don’ts

### Do
*   **DO** use "Breathing Room." Increase margins by 20% more than you think is necessary to maintain a premium feel.
*   **DO** use icons with a `2pt` stroke weight to match the "Rounded" typography vibe.
*   **DO** use `surface_bright` for tooltips to make them clearly legible against the dark UI.

### Don’t
*   **DON’T** use pure black (#000000) for backgrounds; it kills the "Glassmorphism" effect. Use `surface_container_lowest`.
*   **DON’T** use high-contrast white text for captions. Drop the opacity of `on_surface` to 60% for secondary metadata.
*   **DON’T** use sharp corners. Everything in this system—from checkboxes to main containers—must utilize the Roundedness Scale (min `md`).