# Continue Budgetmates from the implemented personal UI

**Start with [docs/BUILD-PLAN.md](docs/BUILD-PLAN.md).** It is the owner's approved plan and wins over this file. Current progress is in [docs/STATUS.md](docs/STATUS.md). Screen phases are in [docs/SCREEN-MAP.md](docs/SCREEN-MAP.md). The priority work and business limits below describe Codex's early version.

Read README.md, Budgetmates-Context.md, GOAL.md and docs/cards. Preserve the visual direction and working personal flow. Treat planning examples as test data. Never seed a user, balance, institution, transaction or goal on first run. Do not connect the UI to the hardcoded demo endpoint. Inspect repository changes before merging.

## Source map

- apps/mobile/lib/main.dart owns the five-tab shell, asynchronous saves, loading and retry, review sheets and navigation.
- style.dart defines light and dark tokens and shared components. assets/horizon.png is the original landscape. Keep the logo, right-side balloon, large legible amount, clear action labels, mint and teal surfaces and plum scenario accent.
- forms.dart contains personal setup, settings, entries and purchase preview. All money rules are in packages/money, and screens only show results. lib/data holds the encrypted records behind RecordStore. The app uses DeviceRecords and widget tests use MemoryRecords. lib/data/old_plan.dart only reads plans from the first version.
- design contains a browser reference with session-only state. Match intent and hierarchy in Flutter and verify with native screenshots. The browser cannot validate Flutter layout.
- The earlier financial engine, API and Prisma schema remain separate. Review BM-001 before changing integrations.

## Current business limits

An alias, cleared cash, next payday and buffer create one personal space. Entered bills due up to and on payday count, once or repeating, in full or in part. Regular pay sets the payday, and is cash only once recorded. Marking a bill paid adds an entry linked to the bill by its permanent ID. Undo adds a linked entry and reopens the bill. History is append-only. Persisted values are integer centavos. Goals can hold money set aside in their own accounts. The purchase check compares cash, saving first and installments. Installment plans are debts with fixed dates. Assistant uses preset questions and local arithmetic. No imports, shared membership, remote history, automatic income or AI provider is connected.

## Priority work

1. Verify clean native builds, analyzer, keyboard behavior, 320/390/430 widths, large text, screen readers, dark mode, reduced motion, protected storage and lifecycle on both platforms. Confirm the storage dependency and review generated runners. Test interruption during save and repeated submission. Keep production inputs out of fixtures and logs.
2. Implement a typed personal forecast API and client repository with authenticated per-space access. Replace the provisional math with authoritative calculations and parity tests. Preserve offline and stale states. Never treat missing data as zero. Check month boundaries and daylight-independent Manila dates. Add opening-balance corrections and explicit pay-cycle rollover.
3. Migrate snapshot indexes to immutable identifiers before sync. Add balanced postings, idempotency keys, conflicts, reversal links, audit history, data export, deletion and recovery. Keep the local plan readable during migration.
4. Deliver cash versus installments versus save-first comparisons, ongoing costs and dated first breach. Then shared contributions, partner disclosures and reviewed marketplace imports. Never assume consumer API approval. Require explicit consent for each external source.
5. Run the acceptance journeys in the context. Report failures and outstanding dependencies. No auto-publish or live transactions.

## Reproducible checks

Start on a blank plan. Use ₱15,000, buffer ₱1,000 and payday 13 days ahead. Add bills ₱6,000, ₱2,200 and ₱3,000 due 3, 8 and 10 days ahead. Expect ₱2,800. Pay and reverse a bill and check available stays unchanged. Spend ₱350 then reverse to restore ₱2,800. Preview ₱4,000. Expect a ₱1,200 buffer gap and −₱200 lowest cash on day 10. Close and confirm no extra entry. Verify fresh install contains no sample records.
