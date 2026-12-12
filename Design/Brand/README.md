# Fourfold brand — Tilt mark

Ratified 2026-12-12 (direction 14, "Tilt", from the fortune-teller canvas). Replaces the Canon mark.

The closed paper fortune teller, tipped towards the viewer: four pockets rising to a peak, one per lane, each with a lit face and a shadow face. Light from the top left. Thin gaps between the faces are the folds.

## Files

| File | What it is |
|---|---|
| `fourfold-icon.svg` | App icon source. 1024×1024, full-bleed `#15161A` ground, groups `lane-1`…`lane-4`. |
| `fourfold-icon-1024.png` | App icon master for the asset catalog. 1024×1024 RGB, no alpha, square (iOS masks it). |
| `fourfold-mark.svg` | Colour mark, tight crop, transparent. |
| `fourfold-mark@2x.png` | Render of the mark, 1268×1036, transparent. |
| `fourfold-mark-mono.svg` | One-colour mark in Ink `#0D0F14`, faces as opacities, for light grounds. |
| `fourfold-mark-mono-light.svg` | One-colour mark in `#F2F4F7`, for dark grounds. |
| `fourfold-lockup-horizontal.svg` / `@2x.png` | Mark + wordmark side by side, light text, for dark grounds. |
| `fourfold-lockup-stacked.svg` / `@2x.png` | Mark above, wordmark centred, light text, for dark grounds. |
| `icon-composer-layers/lane-1.svg`…`lane-4.svg` | One lane's two faces each on a transparent 1024 canvas, same placement as the icon, for Icon Composer. |

The wordmark in the lockups is already outlined (JetBrains Mono ExtraBold, uppercase), so no font is needed.

## Colours

| Lane | Position | Lit face | Shadow face |
|---|---|---|---|
| 1 coral `#F25959` | back left | `#EA5656` | `#B84444` |
| 2 cyan `#59BFF2` | back right | `#56B9EA` | `#204557` |
| 3 amber `#F2BF40` | front left | `#F4CA61` | `#614D1A` |
| 4 green `#8CD973` | front right | `#568546` | `#38572E` |

Icon ground `#15161A`. Never recolour a lane or swap positions. Lane order matches the app's 2×2 (1 top left, 2 top right, 3 bottom left, 4 bottom right).

## Geometry

- Model: corners (±1, ±1, 0); edge midpoints pulled in to 0.6 at height 0.08; apex (0, 0, 0.6). Viewed from 55° above the horizon, front-on. Light direction (−0.72, −0.38, 0.6).
- Fold gap: 0.745% of the mark's width, made by insetting each face (not by a stroke), so it works on any ground.
- Mark aspect: 1.225 : 1 (width : height).
- Icon: the mark is 70% of the icon's width, centred, nudged 1% below centre.
- No two faces overlap, so the four lane layers stack in any order.

## Lockups

- Horizontal: mark height = 1.5 × the wordmark's cap height; gap = 0.45 × mark height; tracking 0.06em.
- Stacked: mark 62% of the wordmark's width; tracking 0.12em.
- On light grounds, use the icon tile or the ink one-colour mark: the lit amber face loses contrast on `#F2F4F7`.

## Icon Composer (iOS 26)

Background fill `#15161A`, set in Icon Composer, not a layer. One group per lane (four groups, the maximum). The shading is baked into each layer, so turn Icon Composer's own specular down or off if it fights the top-left light. For Clear and Tinted, check the four pockets still read as separate shapes.

## In this repo

`fourfold-icon-1024.png` here is the ONE master. After replacing it, run `sh Scripts/make-fourfold-icons.sh` from the repo root: it copies the master into the app's icon set (`Fourfold/App/Assets.xcassets`) and regenerates the AU extension's 13-size set (`Fourfold/AU/AUAssets.xcassets`), which a host such as AUM needs. `AppIconTests` checks the sizes, the missing alpha channel and that both copies match the master. No Icon Composer `.icon` file exists yet; the layer files are kept for when one is made.

The small mark in the app's header is drawn in code from `fourfold-mark.svg`'s eight triangles (`FourfoldTiltMark` in `Fourfold/Engine/Derivations.swift`, painted by `Fourfold/UI/FourfoldMark.swift`). `AppIconTests` reads the SVG and compares, so after replacing the mark, copy its new coordinates and colours there. The header's wordmark is live text (the system monospaced font, heavy), not the outlined JetBrains Mono of the lockups.

The Canon mark (ratified 2026-10-24) was replaced by Tilt on 2026-12-12; its files are in git history (`bed3d051`).
