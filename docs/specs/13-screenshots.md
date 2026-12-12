# Step 13: Retake the screenshots

## Goal
Retake `docs/screenshot.png` and `docs/report-screenshot.png` at 1600×1200 for the README and a
portfolio page. The old ones were 1100×700 and showed the app in a monospace fallback font:
`styles.css` asks for `system-ui, …, sans-serif`, and the browser that took them had no sans-serif
font installed. No change to application code or CSS.

## Depends on
Steps 5–7 (frontend, Compose, seed data).

## Files

    docs/screenshot.png          # Employees page
    docs/report-screenshot.png   # Report page
    docs/ai-log.md               # entry for the fallback font
    .gitignore                   # .portfolio/ (local copies for the portfolio)
    PLAN.md                      # §12 step list

## Details
- **Stack:** a separate Compose project, so the normal stack and its `pgdata` volume are untouched:
  `docker compose -p timetrack-capture up --build -d`, then the command in
  [seed/README.md](../../seed/README.md) with `-p timetrack-capture`. Seed data only, as it is.
- **Font:** `fonts-inter`, with `system-ui` and `sans-serif` mapped to Inter by a temporary
  fontconfig file outside the repo, passed through `FONTCONFIG_FILE`. The file must keep
  `monospace` on a monospace font, otherwise the width comparison below proves nothing.
- **Capture:** Playwright, after network idle and `document.fonts.ready`.

| Image | Viewport | `deviceScaleFactor` | Content |
| --- | --- | --- | --- |
| `screenshot.png` | 1200×900 | 4/3 | Employees page, Alice Example's timer running, other rows empty |
| `report-screenshot.png` | 1360×1020 | 1600/1360 | Report for Alice Example, Monday 2026-12-07 to Sunday 2026-12-13 |

The report was planned at 1200×900 too, but the week has 14 entries and the page is 1020 px high,
so the total was cut off. The larger viewport fits the page at the same output size.

## Acceptance criteria
- [x] Both PNGs are exactly 1600×1200, with nothing cut off and no browser chrome.
- [x] A test string has different widths in `system-ui` (238 px) and `monospace` (298 px), the browser reports Inter as the rendered font, and the images show a proportional font.
- [x] The Employees page shows Alice Example's running timer with a non-zero elapsed time and no text in the other rows.
- [x] The report covers the current week for Alice Example and shows her running entry and the total.
- [x] Dates are in December 2026; only seed data is visible.
- [x] Copies are in `.portfolio/` (`02-employees.png`, `03-report.png`), which git ignores.
- [x] The README alt texts still match the images.
- [x] No application code or CSS changed.
- [x] The capture project and its volume are removed; `timetrack_pgdata` still exists.

## Commit
`Step 13: Retake the screenshots`
