---
name: verifying-beer-ui
description: Use when developing, migrating, or reviewing Beer CSS (UI_THEME=beer) views, layouts, assets, or system tests in Presupuestop before claiming work is complete or ready to merge
---

# Verifying Beer CSS UI in Presupuestop

## Overview

Presupuestop runs two UI themes controlled by `UI_THEME` (`pure` by default, `beer` for Beer CSS v4). A Beer UI change is **not verified** until it passes: (1) static markup/CSP/Hotwire checks, (2) automated tests under **both** `UI_THEME=pure` and `UI_THEME=beer`, and (3) a live browser visual check across Beer's `l`/`m`/`s` breakpoints in dark mode.

## When to Use

- Adding or editing Beer CSS views (`app/views/**/beer/**`), layouts (`*_beer.html.erb`), or partials (`*_beer.html.erb`).
- Editing `app/javascript/entrypoints/application_beer.{css,js}` or Stimulus controllers used by Beer views.
- Adding `UI_THEME == :beer` controller view prefixes or updating system tests for Beer CSS.
- **Do not use** for backend-only changes (models, migrations, jobs) with no view/asset impact.

## Phase 1: Static Markup, Theme & CSP Audit

Check every changed view, partial, controller, and stylesheet before running tests:

1. **Theme Isolation & Wiring**
   - `ApplicationController` already selects `application_beer` (`RodauthController` selects `authentication_beer`) when `UI_THEME == :beer`. Controllers migrating views must prepend their `*/beer` view prefix only when `UI_THEME == :beer` (see `RodauthController#prepend_beer_view_prefix`)—otherwise `UI_THEME=beer` silently falls back to PureCSS views.
   - No `beercss` imports in PureCSS entrypoints (`application.css`, `application.js`).
2. **Strict CSP & PureCSS Leak Audit** (`config/initializers/content_security_policy.rb`)
   - `style-src` permits `:unsafe_inline` **only in development**; inline `style="..."` breaks silently in `test` and `production`.
   - Run ripgrep scoped to Beer views (no bash `globstar` required):
     ```bash
     rg -g '**/beer/**' -g '**/*_beer.html.erb' 'pure-|style=|<script' app/views/
     ```
   - Replace inline styles with Beer utility classes or rules in `application_beer.css`.
3. **Beer CSS v4 Markup Conventions**
   - Floating label fields (`<div class="field label border">`): place `<input>`/`<select>`/`<textarea>` **before** `<label>`; render validation errors in `<span class="error">`.
   - Radios and checkboxes: wrap input + `<span>` inside `<label class="radio">` or `<label class="checkbox">`. In Capybara system tests, pass `allow_label_click: true` to `choose`/`check`.
   - Actions & feedback: use Beer classes (`button primary`, `row right-align`), Material icons (`<i>name</i>`), and `_flash_beer.html.erb` (`snackbar active`) for flash messages.
4. **Hotwire, Stimulus & I18n Contracts**
   - Preserve existing Turbo Frame/Stream DOM IDs (`dom_id(...)`, `tbody#expenses_tbody`, modal/nested frames) so `*.turbo_stream.erb` responses work in both themes.
   - Preserve Stimulus hooks (e.g., `currency` via `form.currency_field`, `addition`, `cat-select`, `input-navigate`, `turbo-reload`, and `lock` + `turnstile:success->lock#enableTags` on Turnstile auth forms).
   - Keep `config/locales/en.yml` and `config/locales/es-MX.yml` in sync; no hardcoded user-facing strings.

## Phase 2: Automated Verification (Both Themes)

Run all commands in order and inspect fresh output. Skipping `UI_THEME=beer` never exercises Beer views; skipping default `pure` misses regressions that fail CI.

```bash
# 1. Precompile assets if app/javascript/ or Beer entrypoints changed
RAILS_ENV=test bin/rails assets:precompile

# 2. Lint
bin/rubocop --parallel

# 3. Unit & integration tests (both themes)
bin/rails test
UI_THEME=beer bin/rails test

# 4. System tests in headless Chrome (both themes)
bin/rails test:system
UI_THEME=beer bin/rails test:system
```

## Phase 3: Live Browser Visual Check (`UI_THEME=beer`)

Automated tests do not catch broken floating labels, dark-mode contrast, or responsive overflow.

1. Start the app with `UI_THEME=beer` exported:
   ```bash
   UI_THEME=beer foreman start -f Procfile.dev
   # or separately: UI_THEME=beer bin/rails s  and  bin/vite dev
   ```
   *(Seeded login from `bin/rails db:seed`: `default_account@example.com` / `password`.)*
2. Inspect every changed page in a real browser (interactive browser tool or headless Chrome screenshots) across Beer's three layout breakpoints:
   - **Desktop `l`** (`1400x900`) — `<nav class="left max l">`
   - **Tablet `m`** (`800x1024`) — `<nav class="left m">`
   - **Mobile `s`** (`375x812`) — `<nav class="bottom s">`
3. Confirm on each changed page:
   - `<body class="dark">` contrast and readability (inputs, labels, tables, charts, error text).
   - Zero browser console errors and zero CSP violations *(note: dev mode allows `style-src :unsafe_inline`, so inline-style CSP enforcement is caught by Phase 1 grep and `test` mode, not dev console)*.
   - No horizontal overflow; floating labels don't overlap values; modals/dialogs and flash snackbars open and dismiss cleanly.
   - Interactive flows work live (Turbo Stream create/edit/delete, validation errors, cascading selects).

## Quick Reference

| Check | Command / Target | Catches |
|-------|------------------|---------|
| CSP & hygiene | `rg -g '**/beer/**' -g '**/*_beer.html.erb' 'pure-\|style=\|<script' app/views/` | Production CSP blocks, PureCSS leaks |
| Assets | `RAILS_ENV=test bin/rails assets:precompile` | Stale Vite/Beer CSS bundles in system tests |
| Lint | `bin/rubocop --parallel` | Style & Rails/Capybara cop offenses |
| Pure suite | `bin/rails test && bin/rails test:system` | Regressions in default CI theme |
| Beer suite | `UI_THEME=beer bin/rails test && UI_THEME=beer bin/rails test:system` | Broken Beer views, Turbo IDs, Capybara selectors |
| Visual check | `UI_THEME=beer` server at `1400`, `800`, `375`px | Label order, dark contrast, overflow, console errors |

## Common Mistakes & Rationalizations

| Excuse | Reality |
|--------|---------|
| "`bin/rails test` already passed" | Default `UI_THEME` is `pure`; Beer views were never rendered. |
| "I only ran `UI_THEME=beer` tests" | CI runs `UI_THEME=pure`; shared controller/partial edits can break PureCSS. |
| "`UI_THEME=beer` passed, so Beer views work" | Without `lookup_context.prefixes.unshift(...)`, Rails silently renders the PureCSS view. |
| "Inline `style=` worked in dev" | CSP allows `:unsafe_inline` only in development; it fails in test/production. |
| "System tests pass, no need for visual check" | Capybara won't catch reversed `.field.label` order, dark-mode contrast, or mobile overflow. |
| "Only CSS changed, skip precompile" | System tests serve compiled `public/vite-test` assets; stale CSS hides regressions. |

## Red Flags — STOP Before Claiming Done

- Claiming verified after running tests for only one `UI_THEME`.
- Adding `app/views/<resource>/beer/` views without wiring `UI_THEME == :beer` prefix lookup.
- Leaving any `style="..."` attribute in Beer views.
- Skipping `assets:precompile` after touching `application_beer.{css,js}`.
- Skipping the `l`/`m`/`s` visual check on new or migrated Beer screens.
