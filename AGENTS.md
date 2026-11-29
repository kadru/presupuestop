# AGENTS.md

Guidance for AI coding agents working in **Presupuestop**, a personal budgeting and monthly expense tracking web application built with Ruby on Rails.

## Tech Stack

- **Backend:** Ruby `3.3.14`, Rails `7.2.x`, PostgreSQL 16 (`citext`, `plpgsql`)
- **Authentication:** Rodauth (`rodauth-rails`, `rodauth-i18n`) with WebAuthn/passkeys (`webauthn`) and Cloudflare Turnstile (`lib/turnstile.rb` via `httpx`)
- **Background Jobs:** GoodJob (`good_job`), mounted at `/good_job`
- **Frontend:** Hotwire (`turbo-rails`, `stimulus-rails`), Vite (`vite_rails`, `yarn`), PureCSS, ECharts, Inputmask
- **Testing:** Minitest, Shoulda Matchers, FactoryBot, WebMock, Capybara + Selenium (`headless_chrome`) + `capybara-lockstep`
- **Quality & Hooks:** RuboCop (with Rails, Performance, ThreadSafety, Minitest, Capybara, FactoryBot, Rake plugins), Brakeman, Commitlint (`@commitlint/config-conventional`), Lefthook

## Project Structure

- `app/models/` — ActiveRecord models (`Account`, `Category`, `Subcategory`, `Expense`) and value/config objects (`AmountUnit`, `CurrentMonth`, `Config`)
- `app/controllers/` — Controllers; inherit from `AuthenticatedController` for authenticated endpoints
- `app/misc/` — Rodauth configuration (`rodauth_main.rb`, `rodauth_app.rb`)
- `app/form_builder/` — Custom `ApplicationFormBuilder` (configured as Rails default form builder)
- `app/resources/` — JSON serializers (e.g., `CategoryAmountResource` for dashboard charts)
- `app/javascript/` — Vite source directory (`entrypoints/`, `controllers/` for Stimulus, `charts/` for ECharts, `stylesheets/` for CSS)
- `lib/turnstile.rb` — Cloudflare Turnstile siteverify client and view helpers
- `config/categories.yml` — Default categories/subcategories seeded per account on signup
- `config/locales/` — Translations for `en` and `es-MX` (plus Rodauth locales)
- `test/` — Minitest unit, integration, and system tests, plus `test/factories/` and `test/utils/webmock_stubs.rb`

## Architecture & Conventions

### Domain & Data Model
- Every resource is scoped to an `Account` (`current_account` via `rodauth.rails_account`). Always scope lookups through `current_account` (e.g., `current_account.expenses.find(...)`).
- `Account` -> `Category` -> `Subcategory` -> `Expense`. Deleting a `Category` or `Subcategory` nullifies `expenses` (`dependent: :nullify`); deleting a `Category` destroys its `subcategories`.
- New accounts automatically receive default categories/subcategories from `config/categories.yml` via `Account#create_categories!` in `RodauthMain`'s `after_create_account` hook.

### Money & Dates
- `Expense#amount` is stored as **integer cents** (`Expense::FACTOR = 100`).
- Forms bind to the virtual decimal attribute `Expense#amount_unit` (which converts to/from cents) and use `ApplicationFormBuilder#currency_field` (attaches the `currency` Stimulus controller with `inputmask`).
- Use `AmountUnit.new(cents)` when converting summed cent amounts to currency units.
- `Expense#month` (`date`) defaults to `CURRENT_DATE`. Use `CurrentMonth.new(param)` to parse/default the selected month and compute `prev_month` / `next_month`.

### Controllers, Views & Hotwire
- Controllers pass data to views via explicit `render :action, locals: { ... }` rather than instance variables.
- Prefer Turbo Streams (`*.turbo_stream.erb`) for interactive CRUD mutations (expenses, categories, nested subcategories).
- Dashboard charts fetch JSON from `Dashboard::ExpensesController` (`amount_by_category`, `amount_by_subcategory`) serialized by `CategoryAmountResource`.
- Stimulus controllers in `app/javascript/controllers/**/*_controller.js` are auto-registered via `stimulus-vite-helpers` in `app/javascript/controllers/index.js`.
- Use I18n keys (`t(...)`) for user-facing strings; keep `en` and `es-MX` locales in sync.

### Authentication & Captcha
- Rodauth runs via Sequel sharing ActiveRecord's PostgreSQL connection (`app/misc/rodauth_main.rb`).
- `RodauthController` enforces Cloudflare Turnstile (`Turnstile.siteverify`) on `POST` requests for `login` (password phase), `create_account`, `verify_account_resend`, and `reset_password_request`.
- GoodJob dashboard at `/good_job` is protected by HTTP Basic Auth (`GOOD_JOB_USERNAME`, `GOOD_JOB_PASSWORD`).

## Common Commands

```bash
# Run dev servers (Rails + Vite)
foreman start -f Procfile.dev   # or run `bin/rails s` and `bin/vite dev` separately

# Database setup & seed (creates default_account@example.com / password)
bin/rails db:prepare
bin/rails db:seed

# Run unit and integration tests
bin/rails test

# Run a single test file or test line
bin/rails test test/models/expense_test.rb
bin/rails test test/models/expense_test.rb:21

# Run system tests (headless Chrome)
RAILS_ENV=test bin/rails assets:precompile   # needed after asset changes
bin/rails test:system

# Linting
bin/rubocop --parallel
```

## Testing Guidelines

- Minitest uses `describe`/`it` aliases for Shoulda's `context`/`should` (defined in `test/test_helper.rb`).
- Use FactoryBot (`create`, `build`) rather than fixtures.
- Use `translate!` in tests so missing I18n keys fail loudly.
- WebMock blocks external HTTP requests in tests. When testing auth flows that hit Turnstile, stub verification with `stub_turnstile_site_verify` from `test/utils/webmock_stubs.rb`.
- System tests (`ApplicationSystemTestCase`) use headless Chrome with a virtual WebAuthn authenticator and `capybara-lockstep`. Use `login(email:, password:)` helper for authenticated system tests and `ApplicationIntegrationTest#login` for integration tests.
- Required test environment variables (configured in `.env.test` and CI): `DATABASE_URL`, `DEFAULT_FROM_MAILER`, `TURNSTILE_SECRET_KEY`, `TURNSTILE_SITE_KEY`.

## Verification

Before completing any task or claiming tests pass, always run:
1. `bin/rubocop --parallel`
2. `bin/rails test`
3. `bin/rails test:system` (run `RAILS_ENV=test bin/rails assets:precompile` first if assets changed)

## Code Style & Git Workflow

- **RuboCop:** Must pass cleanly (`bin/rubocop --parallel`). Double-quoted strings are enforced, `frozen_string_literal: true` is expected, and top-level class/module documentation comments are required outside `db/migrate/` and `test/`.
- **Commits:** Follow [Conventional Commits](https://www.conventionalcommits.org/) (e.g., `feat:`, `fix:`, `chore:`, `style:`, `test:`, `refactor:`). Enforced locally by Lefthook (`lefthook.yml`) and on PRs by `commitlint` in CI.
- **CI Checks:** Every PR runs RuboCop, Commitlint, Brakeman, Unit Tests, and System Tests (`.github/workflows/ci.yml`, `.github/workflows/brakeman.yml`).
