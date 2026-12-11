# Step 12: README for portfolio presentation

## Goal
Present TimeTrack as a small application whose value is in its engineering decisions: a reader
should understand what it does and what makes it more than CRUD within two minutes, then find
every detail that the current README holds one click away. Documentation only: no change to
application code, tests, dependencies or deployment configuration.

## Depends on
Steps 1–11.

## Files

    README.md                  # reorganized
    docs/development.md        # new: dev container, dev loop, tests, configuration and secrets
    docs/api.md                # new: endpoint reference, errors, curl example
    docs/ai-engineering.md     # new: models and roles, workflow, example prompts, bug summary table
    PLAN.md                    # §11 README outline points to this spec

PLAN.md stays the design reference. The new files hold what moves out of the README; they link to
PLAN.md instead of repeating its design explanations. `docs/ai-log.md` stays the full bug log.

## README structure

1. **Overview**: the business problem and the four features (employees, start/stop timer,
   report per employee and period, persistent storage); an independent portfolio project that
   started from a take-home exercise; no authentication, fictional data. CI badge, both screenshots.
2. **Engineering highlights**, problem → approach → benefit, each verified against the code:
   - Database concurrency: service check + partial unique index `ux_time_entries_one_running`,
     23505 → 409 for concurrent starts; conditional `UPDATE … WHERE stopped_at IS NULL` for
     concurrent stops (0 rows → 409); why a check-then-act in the service alone races.
   - Time handling: `DateTimeOffset` UTC / `timestamptz`, local time only in `core/time.ts`,
     half-open `[from, to)`, clipping, running entries counted to now and excluded from future
     periods, `TimeProvider` / `FakeTimeProvider`.
   - API correctness: thin endpoints, rules in services, `AppException` subclasses → one
     `IExceptionHandler` → RFC 7807 (`application/problem+json` regardless of `Accept`),
     404 / 409 / 422 semantics, 366-day report limit.
   - Security and configuration: `.env` credentials, Compose secrets at `/run/secrets`,
     `AddKeyPerFile`, nothing in repo, images or container env, fail-fast on a missing connection
     string, never logged; local Compose secrets are plain files, a real deployment would use an
     encrypted secret store behind the same configuration key.
3. **Architecture and stack**: a Mermaid diagram of what exists (browser → `web` nginx serving
   Angular and proxying `/api` → `api` Minimal API → services → EF Core + Npgsql → `db`
   PostgreSQL 17 with the `pgdata` volume; Compose secrets into `api` and `db`); a stack table;
   one paragraph on why there are no repositories, MediatR or AutoMapper; migrations on startup.
4. **Quick start**: unchanged commands (clone, `.env`, password, `compose up --build`, URL,
   optional seed), persistence; `down -v` marked as deleting all data; link to
   `docs/development.md`.
5. **Testing and quality**: real Postgres, database per test class, `FakeTimeProvider`, parallel
   start/stop races, report boundaries, persistence across restarts, Vitest, CI with image
   builds. Counts only as dated CI figures. Three to five named regression tests.
6. **AI development workflow**: PLAN.md → per-step specs with acceptance criteria → CLAUDE.md
   rules → one step per commit; review by a different model (Sonnet 5.5 `/code-review`, step 8)
   and a later separate Opus 5.5 review session (step 10); tests, clean-clone and browser checks;
   failing test before each fix. No implementer/reviewer subagents (not used here). Three
   examples with the lesson: concurrent stops, running entries in future periods, stale
   responses. Links to `docs/ai-engineering.md` and `docs/ai-log.md`.
7. **Documentation**: table of PLAN.md, CLAUDE.md, specs, AI log, API reference, development
   guide, AI engineering notes, seed data.
8. **Scope and limitations**: implemented vs not implemented; possible improvements as today.
9. **License**: MIT.

## Acceptance criteria
- [x] Purpose and engineering differentiators are clear from the overview and highlights alone.
- [x] Concurrency and time handling are the first two highlights.
- [x] The diagram shows only components that exist (checked against compose, nginx.conf, Program.cs).
- [x] The Quick start is complete; destructive commands are marked.
- [x] Every test claim names a test or a dated CI run; no coverage or performance claims.
- [x] The AI workflow matches the git history, the specs and `docs/ai-log.md`; models per role are accurate.
- [x] Everything in the old README is in the new README or a linked document (checked section by section).
- [x] All relative links and anchors resolve, images exist, commands are unchanged or re-run.
- [x] Implemented and planned features are clearly separated.
- [x] `git diff --stat` shows only Markdown files (and the report screenshot).
- [x] A separate review by a different model was run; findings and decisions are in the commit body.

## Commit
`Step 12: README for portfolio presentation`

## Revision after a second review
A review of the published PR found overstated or missing claims; fixed in a follow-up commit:
the DST test does not exercise DST in CI (UTC runner), a known-limitations list (no auth,
migrations at startup with schema rights, plain HTTP, port on all interfaces, plain-file
secrets), "one commit per step" corrected, "external review" renamed to the separate Opus 5.5
review, unticked criteria in specs 01, 02, 05, 10 and 11 ticked with evidence or marked
"not run" with the reason, a Details column in the highlights, fenced Quick start blocks,
"dev container" casing, and a line on coverage and static analysis. The review's claim that
migrations run "with no lock" was not adopted: EF Core 9+ takes a migration lock.
