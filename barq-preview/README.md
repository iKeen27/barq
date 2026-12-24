# Barq interface study

Open Barq.html directly in a desktop browser. The single-file build includes the fonts, icons, styles and JavaScript. No local server, Windows bridge or elevation is needed. The fixed resource links intentionally open external sites when clicked. Report export and browser printing work locally. The other operations and window controls are simulated. Preferences use browser local storage when available. Session data resets on reload.

This is an independent review prototype. It has no release status. Do not package it in the customer ZIP. Keep the production desktop, previous candidate and recovery formats separate. The next step is visual feedback before deciding whether to plan the production migration.

## Scope

The eleven destinations demonstrate the proposed navigation, light and dark themes, Arabic and English layout, preview queue, review dialogs, activity history and sample reports. The content is representative. Tweaks uses a subset of settings. Config shortcuts and OBS examples do not execute operations. Charts, hardware and comparisons are synthetic. PDF uses the browser's print dialog. App installation and removal are determined by simulated installation state.

## Development

Run npm ci --ignore-scripts and npm run build from this folder. The build reads PNG files from ../ui/app-icons. See ../ui/app-icons/SOURCES.md for their provenance. Run node check.cjs for the offline navigation and sample workflows. Run node improve.cjs for the default motion, keyboard, hover and in-memory print checks. These checks use disposable headless Chrome contexts.

## Components and references

- shadcn/ui Button and Input, reused from ../desktop/frontend/src/components. Chart from https://ui.shadcn.com/r/styles/new-york-v4/chart.json with local cn import.
- Magic UI Animated List, reused from the desktop. Number Ticker from https://magicui.design/r/number-ticker.json with local cn import.
- Phosphor React icons, Motion, Recharts and Radix UI. Fontsource Geist, Geist Mono and IBM Plex Sans Arabic. See package-lock.json and embedded license notices.
- Design references include https://developer.apple.com/design/human-interface-guidelines/materials and https://ninite.com/ for selection and review. The logo is an original SVG concept.

## Liquid Glass preview

The clear and frosted materials use rounded SVG displacement maps generated locally on resize, with separate CSS edge highlights. The effect follows the browser refraction approach discussed at https://kube.io/blog/liquid-glass-css-svg/. Pointer tracking is disabled under reduced motion. Opaque mode skips displacement and reflections. Run node glass-check.cjs to compare the rendered sidebar with and without refraction in Chrome and verify interaction modes. Before-Glass.png preserves the previous default view.


## Pointer lighting

The sidebar, page content and portal dialogs each track nearby cards within their own scroll area. Run node sections-check.cjs to exercise all eleven destinations, review rows and collapsed navigation. Run node proximity-check.cjs for the gap highlight, motion preferences and sidebar overflow regression.

## Activity and remaining work

The preview can simulate failure of the final program from the review dialog. The top pill shows overall progress, each app card shows its own progress, and only the failed selection remains queued for retry. The report retains both attempts. Run node activity-check.cjs to exercise that workflow and the active update profile indicator. Border Beam is from https://magicui.design/r/border-beam.json with a local cn import and equivalent CSS in style.css.

Before production work, review the preview with the owner. Remaining design differences include sample-only settings and outputs, owner review of the new mark and customer contact details. Preserve the real app's saved lists, device findings and recovery actions in the migration. PLAN.md reflects fixed Links, Presets and the preview design. Production migration still requires owner approval. A separate packaged guest validation is required after migration. No production release has been approved.

## Launch identity

Barq.svg provides the outline for the brand, receipt, intro and browser icon. The preview draws the mark and reveals the wordmark in under 1.5 seconds. Click or press Escape to skip. Automatic playback respects reduced motion and the saved skip preference. Run node launch-check.cjs to verify launch and replay.

### Studio and report preview

The two original SVG covers represent independent OBS profiles and scene collections. See [OBS Profiles](https://obsproject.com/kb/profiles). Simulated restore only changes its own selection. Report totals count current differences from the sample starting state. Cleanup shows the most recent completed cleanup. The privacy checkbox omits hardware specs from the exported DOM. Keep the simulation notice visible. No personal contact or actual customer data is included.

Run `node studio-check.cjs` after building for delayed hover, keyboard focus, independent restores, private HTML and PDF rendering. See the resource evidence table in ../PLAN.md for source links and limitations. External performance examples never enter the report. The competitive.jsx module supplies the same published data to Tests and Tweaks. The Tests source links open only on user request.

## Identity review

Run node build.cjs and then node identity-check.cjs. The build generates Barq-icon.svg from the same bolt path as Barq.svg. The check renders the icon at 17 sizes from 16 to 256 pixels, packs Barq-preview.ico, checks decoding in Chrome and produces Identity.png. It compares sidebar and receipt lettering and checks the actual light and print colors. See [Windows icon construction](https://learn.microsoft.com/en-us/windows/apps/design/style/iconography/app-icon-construction) for sizing guidance. Browser verification excludes Windows Explorer and taskbar previews. Keep the icon in the prototype pending owner review.

Tests opens the Fortnite filter by default. benchmarks.jsx adds in-game and power-plan comparisons. The studio check covers all five game filters and keyboard evidence on all 13 sample toggles.
