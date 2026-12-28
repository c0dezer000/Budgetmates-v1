# Budgetmates
A Philippine mobile planner for individuals and partners. Before checkout, show what is available until payday, the first shortfall date, and the effect on shared goals after ongoing costs.

## Current state
Local onboarding only. Synthetic examples. No banking, shopping APIs, payments, personal records or cloud model calls. The Flutter pilot and NestJS demo endpoint are separate. They are not a production ledger. See docs/cards for the next decisions.

Run the offline contract tests from the repository root with Node 24:

    node --test packages/financial-engine/test.mjs

Use AI Workspace > Budgetmates > Onboarding. Mobile finance v1 is enabled deliberately. A missing lockfile blocks readiness. Do not turn the checks off. Use BM-001 to complete dependency review, lockfiles and native project creation. Do not choose Go live with placeholder identities, an unreviewed repo or unverified gates.

- apps/mobile contains Flutter UI, widget and integration test sources. No generated iOS/Android platform folders yet.
- apps/api contains a NestJS /api/v1/demo/payday source endpoint and tests. It returns centavos and uses synthetic values.
- packages/financial-engine contains a Node reference fixture with 12 financial tests and 2 supporting tests.
- database contains a draft Prisma schema and temporary PostgreSQL rollback rehearsal. No database created.
- docs/cards tracks the local backlog. These files are proposed work, not published GitHub issues.
