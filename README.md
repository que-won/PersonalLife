# MyLife System

MyLife System is a private, extensible personal life management application built with Vue 3, TypeScript, Tailwind CSS, Pinia, and Supabase.

## Phase 1 foundation

- Supabase authentication and session handling
- Responsive application shell and navigation
- Personal profile and application settings
- Password, authenticator-based MFA, and session security controls
- Time zone and USD/LRD currency preferences
- Row-level security and audit-log foundations
- Persistent appearance, notification preferences, and sidebar visibility
- Searchable navigation and account/session actions
- PWA support and Netlify SPA routing

## Phase 2 finance (in progress)

- Currency-specific financial accounts and opening balances
- Income, expense, and same-currency account-transfer records
- Recorded reporting currency and exchange rate for converted income/expenses
- Database-calculated account balances and period-filtered cash-flow totals
- Account archival rather than destructive removal
- Per-user row-level security and audit events for financial changes
- Category budgets, ledger-derived spending, and savings goals linked to dedicated accounts
- Payables and receivables with ledger-linked payments and outstanding balances
- Subscription renewals that create expenses and advance the next renewal date
- Investment contributions, withdrawals, and dated market valuations
- Personal goals with target dates, priorities, status, and progress tracking
- Achievements, education and skills, career planning, projects, and nested tasks
- Private journal entries, relationship notes, and health/wellness logs

Transfers affect linked account balances but are excluded from income and expense summaries. USD and LRD totals remain separate unless the transaction records an exchange rate into the chosen reporting currency.

Debt interest rates are recorded for reference and do not accrue automatically. Investment market-value changes are shown as unrealized gains/losses, not cash income. Investment withdrawals are capped at invested principal; record realized profit separately as income.

## Architecture

- `src/views` — routed application screens
- `src/layouts` — application and authentication layout composition
- `src/stores` — Pinia state
- `src/lib` — external clients and reusable utilities
- `src/router` — route definitions and authentication guards
- `supabase/migrations` — PostgreSQL schema migrations

All personal records use UUID ownership keys and Supabase Auth identities. Every user-owned table will have row-level security. Financial transactions and future cross-module workflows will use database constraints and server-side RPCs rather than disconnected frontend calculations.

## Local setup

1. Copy `.env.example` to `.env.local`.
2. Add your Supabase project URL and publishable key. The publishable key is safe for browser-side Vite configuration; do not add a service-role key.
3. Authenticate and link the Supabase CLI to your project, then apply migrations:
   ```powershell
   npx supabase login
   npx supabase link --project-ref your-project-ref
   npx supabase db push --remote
   ```
4. Install and run:
   ```powershell
   npm install
   npm run dev
   ```

Never place Supabase service-role keys or private credentials in Vite environment variables or frontend source.

## Commands

- `npm run dev` — development server
- `npm test` — Vitest tests
- `npm run build` — type-check and production build
- `npm run preview` — preview the production build

## Deployment

Create a Netlify site and configure `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` as build environment variables. `netlify.toml` provides SPA routing.

## Implementation roadmap

1. **Foundation** — authentication, layout, profile, settings, security, dashboard
2. **Finance** — accounts, transactions, budgets, savings, liabilities, investments
3. **Growth** — goals, achievements, education, career, projects, tasks, habits
4. **Personal life** — journal, relationships, health, spiritual life, commitments
5. **Resources** — assets, wishlist, digital vault, memories, life timeline
6. **Intelligence** — analytics, reports, exports, reminders, optional authorized AI
