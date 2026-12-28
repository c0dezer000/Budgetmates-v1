# Budgetmates
**Product brief and acceptance guide • Budgetmates-v1 • 28 December 2026**

Use this as the project context for AI Workspace 0.9.0. It describes intended behavior. Inspect the actual checkout before assigning a status to any feature. The final section contains isolated workflow tests. Only the task selected by the owner is active.

## 1. The decision we help someone make

“Can we afford this purchase, when can we buy it, and what will it cost us afterward?”

A person can have ₱15,000 on hand, a positive month-end forecast and just ₱2,800 available before payday. A financed laptop may fit the first paycheck and still leave them short later. Budgetmates should identify the date, amount, bill and people affected, then show a workable alternative. The user can explore alternatives privately before committing any money.

Start with Philippine households using PHP and Manila dates. Support a salaried individual with several paydays, a freelancer with uncertain receipts, a couple with private accounts, and a household coordinating shared costs. Begin with an individual and a couple. Broader group features follow after access rules work.

**Product outcomes**

- Within the first useful session, show a dated spending limit with an understandable breakdown or name the missing data.
- Before checkout, compare cash, saving first and installments over the same ownership period. Explain any delay to an existing goal.
- After checkout, reconcile the actual purchase, track later costs, adjust the forecast and avoid duplicate payments.
- Let partners agree on contributions while each retains control of private information.
- Measure time to first accurate forecast, correct explanations of a shortfall, duplicate postings, successful reversals and privacy failures. A faster flow with incorrect totals fails.

### Scope boundaries

The app records and forecasts money. Payments, loan applications, marketplace checkout, investment recommendations and moving funds are outside the pilot. Synthetic examples only. An internal demo may simulate authentication and imports, with visible labels. Production requires real identity and permission checks. Pricing, subscriptions, launch dates and provider approvals remain undecided.

## 2. End-to-end experience

1. **Establish a starting point.** Select personal or shared space. Enter a dated cleared balance, protected money, next reliable pay, essential obligations and minimum buffer. Skip optional setup. Never invent a salary for a new user.
2. **Build the timeline.** Combine salary, side jobs, business receipts and other declared income. Support weekly, every two weeks, twice monthly, monthly and irregular schedules. Separate scheduled, received, uncertain and missed events. Explain which ones the baseline includes. A paycheck already in opening cash cannot be added again.
3. **Check today's decision.** Home shows available until payday, next pay date and lowest projected balance. Tap the amount to see its sources. Log an expense, correct it, or reverse it. All affected screens recompute from the same records.
4. **Plan a want.** Enter a target, desired date, existing savings, payment terms and recurring ownership costs. Compare total paid, cash needed today, tightest date, effect on other goals and earliest feasible start. Allow a cheaper item, a later date, a changed contribution or a different quote. Show assumptions and unknowns.
5. **Coordinate.** Choose what each person discloses. Propose a split, obtain agreement and distinguish pledges from actual contributions. A shortfall leads to voluntary cover, revised shares or a later date. Notify affected members without revealing private transactions.
6. **Commit deliberately.** Saving a simulation changes only the plan. Creating a goal reserves an allocation according to the chosen schedule. Confirming a purchase creates the actual transaction, liability where applicable, future dues and ownership schedule exactly once. Show a review screen before each commitment.
7. **Reconcile monthly.** Match imported rows to existing plans, handle partial payments, late income, returns and credits, then reconcile starting and closing balances. Explain changes to the next month. Keep an audit trail and allow correction.

### Delivery boundary

The first working slice covers onboarding through payday, an expense and reversal, a non-posting scenario, and one shared goal. The next slice adds reviewed sample imports and multi-provider schedules. The screen catalog below covers the wider product. Reviewer controls, canvas navigation and sample-world switching belong only in test tools. Assistant, reports, integrations and account-management depth must follow the underlying data and permission checks.

## 3. App structure and business processes

Five persistent root tabs in order: Home, Activity, Planner, Goals, Assistant. A labeled Add control opens quick actions for expense, income, transfer, receipt, installment, contribution and purchase simulation. Avoid a sixth tab. Show active space and a privacy eye on financial roots. Space switcher, profile and inbox are accessible from Home. Hide tabs during focused full-screen flows. Use a sticky summary on multi-step forms and a final review that says what will change.

### A · Entry, identity and initial setup

- A01 Welcome with Try demo, Start fresh, Sign in. A02 Simulated email verification with visible demo code, incorrect and expired code recovery, resend and recovery flow. A03 Local lock and simulated biometric fallback. Never solicit real passwords, OTPs or bank details.
- A04 Choose individual, couple, household or custom group. Set PHP, time zone, pay frequency and first planning goal. A05 Add cash, bank, e-wallet, savings or credit accounts with nickname, masked identifier, opening balance, balance date and availability. Credit limit never increases cash.
- A06 Add one or many income streams with owner, type, amount basis, gross, deductions, net, frequency, expected dates, reliability, active period and sharing eligibility. Support monthly, twice monthly, every two weeks, weekly, irregular and one-time. Preview actual dates including short months. Never deduct tax twice.
- A07 Add bills, existing debts, essential budgets, emergency reserve, savings targets and minimum buffer. A08 Review completeness, first projection and data visibility. Finish opens Home. Skipping optional data creates a resumable checklist. Missing essential data yields an incomplete forecast with an exact next step, never a fabricated zero.

### H · Home and accounts

- H01 Above the fold show space, inbox, “Available until Jan 15”, the amount or shortfall, a “How calculated?” link, balance curve and the next obligation. Below show upcoming payments, shopping commitments, goal progress, shared responsibilities and one ranked action. Opening each row goes to its source. Eye masks amounts throughout the experience including previews and charts.
- H02 Calculation drawer itemizes eligible cash, reservations, dated obligations, pending holds, remaining buffer and first constrained date. Switch Today / Payday / Month. Drill down to records and edit assumptions. H03 Account list and net worth with liquid, restricted and debt balances. H04 Account detail with statement, reconcile, transfer, correction, archive and restore. H05 Income hub with reliable versus variable totals by person/source, expected versus received and late salary handling. Confirming a receipt replaces its forecast event.
- H06 Financial health shows savings rate, debt payments relative to net income, essential-expense coverage in months, cash flow and missing data. Show numerator, denominator and period. Zero denominator gives an explanatory unavailable state. H07 Inbox supports unread filters, snooze, review, resolve and reminder preferences. Marking an alert read never pays a bill.

### T · Ledger, budget and recurring expenses

- T01 Searchable activity timeline grouped by day. Filter by date, space, contributor, account, platform, category, status, payment method and amount. Switch cash movements / purchases to explain differences. T02 Detail shows seller, order lines, discounts, shipping, fees, payment instrument, funding pool, beneficiary, receipt, source, linked plan, audit history and visibility.
- T03 Add/edit transaction. Enter amount, type, date, account, owner, category, note, optional receipt and splits. Support cash on delivery, card, e-wallet, bank and financing. Split totals must reconcile. An undelivered COD order is a pending commitment. Delivery confirms payment only after user confirmation. T04 Transfer between accounts with paired entries. T05 Refund, partial refund, dispute, cancel and corrective reversal with preview of linked impacts.
- T06 Monthly budget by category with planned, actual, committed and remaining. Include personal necessities, family support, adjustable, optional, irregular, contractual and ownership costs. Tap excess to find merchants, propose a reduction, move uncommitted funds and preview the goal impact before accepting.
- T07 Recurring bills and subscriptions. Detect sample recurring patterns, ask to confirm, edit frequency, adjust one occurrence or future series, pause, end, and review annual renewals. Ending a tracking rule never claims to cancel an external subscription. T08 Sinking funds for annual fees, repairs or gifts with due date, saved amount and per-payday allocation.

### I · Import and reconciliation center

- I01 Source picker includes Shopee, Lazada, TikTok Shop, SPayLater, LazPayLater, TikTok PayLater, cards, banks, GCash, Maya and Other. Separate merchant from financing provider. Show direct consumer sync as “Access unverified” unless actually supported. Provide guided sample screenshot, shared receipt, PDF bill, CSV mapping, pasted details and manual entry. Email and Android notification access are simulated opt-ins with scope, preview, denial and revocation. Do not scrape accounts or imply live connections.
- I02 Recreate a “Share to Budgetmates” handoff with selectable fictional receipt images, crop/redact, source selection, processing, retry and cancel. Include unreadable, duplicate and multi-order samples. Use deterministic extraction fixtures. Any unsupported personal file gets an honest manual fallback. No upload of real documents.
- I03 Show receipt and extracted fields together with highlighted evidence. On mobile toggle source / fields while preserving edits. Require review of amount, order ID, plan ID, first due date, installments remaining, fees, paid count, outstanding amount and confidence flags. Missing critical fields block posting. Allow draft and manual correction.
- I04 Detect duplicates using source identity, external ID and payment reference. Similar date/amount alone prompts review. Show existing and incoming records side by side with Match payment, Link bill, Merge, Keep separate with reason, Skip and Undo. A consolidated provider bill can reference multiple orders. Do not create a second debt for the bill total.
- I05 Batch review with accepted, skipped and unresolved counts. Commit only selected valid rows, show updated calendar and before/after obligations, then open the linked plan. I06 Import history with errors, rollback preview, linked records, source retention controls and last successful update.

### P · Calendar, debt and financial projections

- P01 Planner has Calendar, Installments, Forecast and Simulate. Month and agenda views show paydays, due dates, expected contributions, shopping deliveries and projected low balances. Selecting a day reveals opening cash, ordered events, closing cash and actions. Move between months and return to Today.
- P02 Installment hub consolidates providers, loans and cards. Show due this cycle, remaining contractual payments, overdue amounts, final dates and a monthly schedule of payments ending. Separate principal and finance charges when known. P03 Plan detail links to the original purchase, current statement, paid history and future rows.
- P04 Add a plan from checkout or a bill. Support down payment, actual repayment schedule, fees, statement date, first due date, term, prior payments, uneven final amount, responsible payer and reminders. Validate inconsistent totals. Unknown future card payments remain estimates. Do not infer a definite payoff schedule from a minimum payment.
- P05 Record full or partial payment with account, date, amount, allocation and reference. Show remaining due, overdue and next date. Support early settlement using a supplied quote, late fee, rescheduling, reversal and matching a bank import. P06 Show released capacity when plans end. Offer redirect to a goal with amount and effective date. Require approval.
- P07 Daily projection with 30 days, 90 days, 12 months and custom horizon. Select a point to inspect events. Compare baseline with reduced income, delayed salary, increased expenses, one-time emergency, partner absence, combined stress and custom assumptions. Show first deficit, worst balance, duration, recovery and delayed goals. P08 Recovery planner explains the cause and offers quantified actions with preview, accept or dismiss. Do not move contractual due dates without confirmed revised terms.

### G · Goals, shopping and purchase decision

- G01 Wishlist and goals with personal/shared filters, amount saved, projected versus desired date, funding gap and priority. G02 Add a wanted item by name, pasted link, sample screenshot or manual entry. Preserve link without claiming live product lookup. Capture urgency, useful life, price, target date, dedicated savings, priority, dependencies and contributors.
- G03 Ownership worksheet includes delivery, setup, accessories, insurance, annual registration, maintenance, electricity, subscriptions, consumables, replacement, confirmed eliminated expenses, optional resale estimate and analysis horizon. Distinguish reserves from actual costs. Continue ownership expenses after the loan ends.
- G04 Compare cash, financed, delayed purchase, cheaper alternative and save-first. Enter provider terms, down payment, one-time fees, dated payments and actual total. Show cash price, financing premium, initial cash, recurring impact, lifetime cost over the chosen horizon and effect on other goals. Label missing fees and provisional estimates.
- G05 Decision screen leads with “What happens if I buy this today?” Show baseline versus proposal, first failed constraint with amount/date, lowest balance, end-of-plan step down, protected reserve impact and earliest feasible tested date. Scrub purchase timing or change price. Include conservative, balanced and accelerated savings paths with required changes. Offer Save scenario, Compare, Set reminder, Create goal and Record actual purchase. A simulation cannot post a liability.
- G06 Goal detail shows timeline, activity, participants, next contribution and funding gap. Top up, pause, change date, withdraw, archive or reallocate. G07 Resolve competing goals using sequential, simultaneous or custom allocation. Drag priority or use arrow controls. Preview effects on every goal. Total allocations cannot exceed capacity. If infeasible show the gap, no invented completion date.
- G08 Acquisition review converts the selected goal once into a confirmed order, down payment or cash purchase, liability where applicable and future ownership schedule. Release unused earmarks with approval. Preserve comparison to the original plan. G09 Ownership review compares predicted and actual costs, upcoming maintenance and revised monthly impact.

### S · Collaborative spaces and contributions

- S01 Switch Personal, Couple, Household, Travel, Joint purchase or Custom. Create a group, choose currency, invite a fictional member and select admin, contributor or viewer. S02 Simulate pending, accepted, expired, declined and revoked invitations. Preview what will be visible before joining. No real messages.
- S03 Shared dashboard with disclosed income only, total pledged, received, outstanding, available pool, obligations, goals, dependency and member breakdown. Unknown private income is excluded and labeled. Never assume disclosed capacity is salary. S04 Member permissions and “View as” for privacy review. Include capacity-only disclosure. Admin rights do not reveal private ledgers.
- S05 Configure equal, income-proportional, capacity-proportional, fixed, percentage-of-own-income, category-based, custom, hybrid and proposed dynamic splits. Disable strategies needing undisclosed information with an explanation. Show each burden, unallocated gap and effective date. Acquisition responsibility, ongoing ownership costs and recorded ownership shares are separate agreements. Changes affecting another person require simulated acceptance.
- S06 Contribution ledger tracks pledge, due, paid into pool, direct bill paid, advances, reimbursements and remaining. S07 Record payment and split a shared expense. A direct bill paid can satisfy a pledge without adding cash to the group wallet. A voluntary advance creates a separately agreed reimbursement. S08 Handle a missed payment with recovery dates, voluntary cover request, postpone or revise. Never silently reassign the deficit.
- S09 Stress-test one income, a contributor leaving and one month without contributions. Distinguish essential commitments from optional goals. S10 Leave group with outstanding balance review, shared record visibility, consent, ownership notes, transfer of admin role and settlement summary. Preserve history and revoke future access.

### R · Reviews, assistant and preferences

- R01 Monthly report reconciles starting cash, inflows, outflows, closing cash, category variance, platform totals, fees and savings. Compare prior periods, identify lifestyle increases and explain outliers. R02 Monthly close reviews unmatched entries, missed goals, revised assumptions and next payday plan. Generate scoped CSV and print-ready summary from authorized demo records. Provide copyable text if downloads are unavailable.
- R03 Assistant with working suggested questions and editable input. Support “Can I buy this laptop?”, “What is due before payday?”, “Why did spending rise?”, “What if my partner pauses?” and “How can I save ₱90,000?” Use local intent matching and computed answers. Show sources, assumptions, missing details and buttons to the exact relevant simulator or record. Unsupported questions get useful choices. Never invent an answer or modify funds through chat.
- R04 Action center ranks overdue obligations, near-term shortfalls, reserve protection and optional optimizations. Each recommendation has a reason, impact, affected people, review, approve, snooze, dismiss and undo. Recalculate stale proposals before applying.
- R05 Profile and settings include display, reminders and quiet hours, category rules, reserve targets, currency/date formatting, privacy, simulated app lock, device/session review, connections, export, restore sample, delete demo data and help. R06 Audit trail shows actor, timestamp, before/after, source and correction. R07 Offline queue offers retry, compare conflicts and choose a version. Never silently overwrite shared payments.

## 4. Financial behavior contract

Use integer centavos and local calendar dates. Keep people, memberships, permissions, accounts, reservations, transactions, postings, income schedules, orders, bills, installment rows, payment matches, budgets, goals, scenarios, contributions, agreements, imports, alerts and audit entries linked by stable IDs. Persist demo edits in memory across screens. If local persistence is supported, use a versioned demo-only namespace with reset. Indicate session-only mode otherwise. Enforce permissions in derived views including search, exports, assistant and board. Role changes clear inaccessible drafts and navigation history. Client-side demonstration is not real access control.

1. Maintain balanced postings. For a financed item record acquisition once, liability and any cash down payment. A repayment reduces cash and the applicable balance. Show fees once. Distinguish purchase-date spending from repayment-date cash flow. Never sum both. Internal transfers and intra-household contributions cancel on consolidation. Keep outstanding contractual payments distinct from principal.
2. Daily forecast starts with eligible cleared cash. Apply dated inflows and outflows once, replacing scheduled events with matched actuals. Include overdue unpaid amounts immediately. Reserve uncertain holds once. Default to obligations first on same-day timing uncertainty. Exclude unconfirmed variable income from the reliable scenario. Label any future salary assumption. Never spend a pledge as cash.
3. Headroom at each event equals projected cash minus protected funds still inside that balance minus remaining essential reservations not already scheduled minus minimum buffer. Release a reservation as its payment posts. Exclude restricted accounts once. Available now equals max(0, minimum headroom from now through the selected cutoff including opening). Display negative minimum separately as a dated shortfall. Payday cutoff is immediately before the next paycheck. “Monthly surplus” is a separate period measure.
4. Funding gap = max(0, acquisition target less dedicated savings). Required savings = gap divided by remaining funding periods, rounded up to a centavo. Adjust last contribution. Zero capacity with a gap means no feasible date. Check daily timing and competing allocations before proposing any date.
5. Total ownership cost = cash price or down payment plus contractual payments for financed option, plus nonduplicated upfront costs and operating costs over a common horizon, less verified offsets and optional resale. Disclose unpaid obligations beyond horizon. Compare like horizons. A maintenance reserve transfer and subsequent maintenance expense cannot count twice.
6. Evaluate each candidate purchase date against upfront funds, dated headroom, recurring costs, conflicts with protected goals and mandatory commitments across the full term plus a post-term month. Report insufficient information, infeasible, conditional or feasible with reasons. If no date qualifies in the search range, say so. Never infer approval from monthly surplus alone.
7. Individual capacity = reliable net income less individual commitments, protected allocations and agreed personal minimum. Show negative gaps before clamping capacity to zero for allocation. Capacity split = requirement × individual capacity / total capacity. Handle zero denominator, insufficient capacity, rounding residual and caps. Allocate residual centavos by largest fractional remainder with stable member-ID tie break. Never silently redistribute a rejected share.
8. Refund requests remain pending until confirmed. Cash refunds, lender credits and revised schedules are separate events. Never cancel future payments just because a return started. Retain original entries and linked adjustments.

## 5. Reproducible demo worlds

Use synthetic examples only. Freeze the default clock at Jan 2, 2027 Manila time. Keep the following worlds isolated in the reviewer picker. Label them. Do not combine independent balances.

**Personal / main.** Alex ships with ₱15,000 opening spendable cash from Jan 1 pay, the next ₱15,000 on Jan 15, then ₱15,000 on the 1st and 15th monthly. Separate protected savings account ₱20,000 outside eligible cash. Monthly protected transfer ₱5,000 on the 26th. Minimum buffer ₱1,000. Essentials total ₱12,000 monthly, scheduled ₱6,000 on the 5th, ₱3,000 on the 12th and ₱3,000 on the 20th. No other January expenses. These five plans have their next payment in January, one per month inclusive.

| Provider | Due day | Payment | Payments left |
|---|---:|---:|---:|
| SPayLater monitor | 10 | ₱2,200 | 4 |
| LazPayLater | 16 | ₱1,500 | 6 |
| TikTok PayLater | 18 | ₱800 | 3 |
| Card installment | 22 | ₱3,000 | 8 |
| Appliance | 24 | ₱1,200 | 5 |

The monitor originally cost ₱12,000 with six ₱2,200 payments, two already settled before January. Outstanding contractual total across all plans is ₱50,200. January through September scheduled payments are ₱8,700, ₱8,700, ₱8,700, ₱7,900, ₱5,700, ₱4,500, ₱3,000, ₱3,000, ₱0. Jan 14 cash is ₱3,800 and available until payday is ₱2,800. January ends with ₱4,300 after the savings transfer. Do not subtract the buffer as a posted expense.

**Laptop proposal in main.** ₱45,000 cash or twelve payments of ₱4,200 with no down payment or additional fees. For a Jan 2 purchase first payment Jan 25, then monthly on the 25th. Ownership ₱500 monthly on the 27th beginning January. For delayed scenarios start on the next applicable dates on or after purchase. January financed outflow rises ₱4,700. Month-end cash becomes −₱400 and the buffer gap is ₱1,400. Financing premium ₱5,400. Twelve-month financed cost with ownership ₱56,400. Show which dates fail and compare later starts.

**Laptop checkpoints.** January 25 ends at ₱5,100. The January 26 protected transfer leaves ₱100, the first breach of the ₱1,000 buffer. The January 27 operating charge takes cash to −₱400, the first cash deficit. This example assumes all scheduled items settle as planned.

**Import lab.** Clone main without the monitor and without its four remaining dues. Import the fictional monitor bill to restore the main totals. Provide a second image with the first due date obscured. Reimport the same document to test duplication. Include a sample repayment and matching bank debit, plus a pending return followed by a confirmed ₱500 lender credit assigned to the last installment.

**Payday stress.** Independent Jan 1 opening ₱15,000. Spend ₱8,000 on Jan 5, ₱5,000 on Jan 10 and ₱3,500 on Jan 14. Receive ₱15,000 on Jan 15 and spend ₱7,500 on Jan 20. No buffer. Show the Jan 14 ₱1,500 shortfall despite a ₱6,000 positive month-end projection.

**Couple.** Alex and Sam disclose monthly capacities ₱14,000 and ₱11,000. Shared target ₱20,000 per month comprises ₱5,000 running costs and ₱15,000 motorcycle savings. Capacity split ₱11,200 and ₱8,800 total, of which goal shares are ₱8,400 and ₱6,600. Motorcycle target ₱110,000 with ₱20,000 already in its fund. Six complete monthly funding cycles meet the target. In the partial-payment branch Alex adds ₱8,400 and Sam adds ₱5,000. New goal balance ₱33,400. Missing ₱1,600. If no catch-up occurs and normal contributions resume, a seventh cycle is needed. Later ownership costs ₱4,000 monthly split ₱2,240 and ₱1,760. No salary or unrelated transaction disclosure. Include a pending invitation and viewer.

**New user.** Empty ledger and no assumed income. Demonstrate the shortest path from first paycheck to a useful projection, along with skip, resume, denied permission and missing-data states.

## 6. Acceptance journeys for the prototype and app

Provide a reviewer state selector for normal, empty, loading, incomplete, offline, denied, error, duplicate, overdue, insufficient funds, conflict and success. Apply relevant states to each family, with recovery actions. No indefinite loaders. Preserve entered values on retry. Buttons must have pressed, focused, disabled and busy states. Simulated network actions must be labeled. No destructive change without preview and confirmation.

Build a compact QA drawer with executable calculation checks and a manual journey checklist. Report actual pass/fail results only for checks you run. Verify these paths against the same store used by the UI.

| Journey | Actions | Expected observable result |
|---|---|---|
| Board navigation | Search P03, open monitor, inspect, return, zoom out | Correct plan and selection persist. No duplicate phone navigation chrome |
| Quick expense | Main Home → Add → ₱350 cash expense today → Save → Undo | Available until payday moves from ₱2,800 to ₱2,450 and back. Activity and chart agree |
| Bill import | Import lab → Share sample → fix missing day → confirm → repeat | Monthly due goes from ₱6,500 to ₱8,700 once. Four dated rows appear. Duplicate adds zero |
| Repayment | Pay ₱1,000 of monitor → match imported debit → pay balance | ₱1,200 remains after first payment. No second debit on match. Next month untouched |
| Return | Fresh import lab → import monitor → request return → confirm sample lender credit | Pending leaves schedule unchanged. Confirmed last row becomes ₱1,700. No cash windfall |
| Buy or wait | Main → Goals → Laptop → Compare → move purchase → save scenario → cancel | January proposal shows −₱400 and ₱1,400 buffer gap. Baseline ledger never changes |
| Convert | Choose a feasible delayed scenario → record actual purchase on simulated purchase day → reopen | One linked order, twelve payment rows and one recurring ownership rule. No duplicate conversion |
| Timing | Payday stress → Jan 14 → explain → test revised timing | Warning appears before payday despite positive monthly total. Draft does not reschedule a bill |
| Collaboration | Couple → review split → record partial → propose cover → decline → settle missing amount | Gap changes from ₱1,600 to zero only after receipt. No involuntary reallocation. Goal returns to six cycles |
| Privacy | Switch to viewer → search, inspect, export and ask about Sam | No private salary or transactions surface. Edit blocked. Masking hides amounts |
| First use | Reset to New user → skip salary → resume → enter pay and bills | Incomplete state resolves only after required data. Expected income cannot be recorded twice |
| Resilience | Deny import → manual add → offline save → retry → reopen | Draft survives. Exactly one posted record. Corrections visible in audit history |

Before finishing, check every root, back path, form submit, modal dismissal and viewport. Check no side scroll on mobile, no clipped pesos, no unreachable final button, no double-posts, no placeholder pages, no broken share/import simulations. Verify route registry against the listed IDs. Provide a coverage drawer distinguishing implemented interactive routes, simulated external actions and any remaining gaps.

## 7. Design direction for the mobile product

Use **Budgetmates** in the interface, consistent with the supplied seed. The latest comparison example and 0.9 designer brief inform this proposed visual direction. Preserve the overlapping rounded B, ink #102C30, teal #006B60, mint #D9F5E9, light canvas #F5F7F6, white surfaces, slate #435960, plum #6345A5 for alternatives and red #AD3038 for shortfalls. Respect any later approved project tokens. The phone example is a styling reference with separate December data.

- Lead Home with the active space, privacy toggle, one prominent available amount, cutoff date and “How is this calculated?” Follow with a dated cash line, next bills and a goal progress row. Keep full balances secondary. Use a 34 px key amount, 24 px title, 17 px heading, 16 px body and 20 px side margins as scalable starting points.
- The decision screen should say what changes, when and why. Example for the immediate ₱4,000 purchase in January — “You’d be ₱1,200 below your buffer on Jan 12. Your projected cash would be −₱200.” Offer Edit price, Save first and See bills. Never call a buffer gap an overdraft. Label every chart series and give an equivalent readable table.
- Show the baseline alongside the proposed timeline. Make Cash now, Save first and Installments interactive. Provide date, fees, down payment, price and running cost controls. Each input updates the forecast. Back and Cancel must preserve the real ledger. A confirmation screen distinguishes a saved plan from an actual purchase.
- Use short animations for replaced totals, chart transitions, contribution progress and successful saves. Respect reduced motion. Critical facts stay readable throughout. Use accessible names, logical focus order, large touch targets, text in addition to color, screen-reader currency descriptions and dark mode. Inspect 320, 390 and 430 logical widths with enlarged text.
- Reject clipped warnings, mock chart bars, decorative placeholders, unreadable amounts and dead controls. Capture the working path on actual builds. The workflow’s design handoff requires four owner checks and eight ratings totaling at least 90/100, including usability and accessibility each at least 4/5. A rating is a human judgment. It cannot certify calculation accuracy or device behavior.

## 8. Engineering and trust

### Inspect before implementation

The original project seed contains a Flutter pilot and test sources under apps/mobile, a separate NestJS/TypeScript demo endpoint under apps/api, a Node reference package under packages/financial-engine, and draft Prisma/PostgreSQL material under database. The seed describes missing native runners and lockfile work. Check the actual repository, current branches, GOAL.md, policy and docs/cards before claiming any item remains open. Preserve working tests and user changes.

- **Calculation ownership.** Use a single tested financial engine behind the API. Flutter renders typed results, formats currency and collects input. Keep offline demo data clearly marked. Production offline views show last sync time, pending writes and a stale warning. An outdated projection cannot authorize a purchase.
- **Proposed contracts.** A payday query returns as-of date, cutoff, eligible cash, event list, lowest date, minimum headroom, available, buffer gap, cash deficit and assumptions. A scenario request takes the source revision and quote, returning comparable schedules, ownership costs, affected goals and explanation. It produces zero ledger writes. Require explicit confirmation and revalidation to convert it.
- **Ledger integrity.** Each write carries authenticated actor, authorized space, unique request key and intended version. Post balanced entries and associated schedule updates in one transaction. Identical retries return the original outcome. Conflicting payloads require resolution. Reverse with linked compensating entries. Retain who changed what and when. Test simultaneous retries, stale quotes, changed permissions, rounding remainders, leap days and short months.
- **Data access.** Personal records are private by default. Share only explicitly selected amounts, capacities or transactions. An invitation grants no access before acceptance. Owners administer membership, editors act within granted scope and viewers cannot write. Enforce scope on the server for individual objects, totals, notifications, deep links, exports, search, caches and assistant retrieval. Revocation invalidates access and removes cached views.
- **Imported evidence.** Keep source, external references, extraction confidence and reviewer decisions. Ask for unclear dates, fees and totals. Minimize stored attachments and offer deletion. Start with fictional receipts, manual entry and reviewed files. Evaluate each provider’s authorized consumer access, data rights, consent, revocation, failed sync and duplicate handling separately. Never request marketplace passwords, session tokens or real financial records for a demo.
- **Assistant.** Explain deterministic results using permitted facts and link to records. Say which inputs are missing. Treat imported strings as data. Offer drafts only. No autonomous posting, partner disclosure or silent changes to the ledger. Keep production financial data out of development prompts and logs.
- **Operations.** Use protected device storage for credentials, encrypted transport, scoped access, redacted diagnostics and separated test and production environments. Rehearse backups, restore, rollback, deletion and migration with representative synthetic records. Track errors, latency and duplicates without private amounts. Review applicable privacy, distribution and provider requirements before launch.

## 9. Delivery sequence and gates

Use existing card identifiers if present. The following summarizes the supplied seed. Each row depends on its predecessor. Additional work should be proposed separately. Design exploration can run alongside baseline work using synthetic examples.

| Card | Deliverable | Minimum evidence |
|---|---|---|
| BM-001 | Reproducible development baseline | Dependency review, real lockfiles, native runners generated separately and merged carefully, formatting, analysis, type checks, API tests, Prisma validation and disposable database test. List missing SDKs. |
| BM-002 | Connect payday Home | API-backed ₱2,800, correct exclusions and explanation, labeled offline fixture and missing schedule state. |
| BM-003 | Expense and reversal | ₱350 once leaves ₱2,450, concurrent retry unchanged, reversal restores ₱2,800, audit history and rollback intact. |
| BM-004 | Compare before buying | ₱4,000 immediate scenario and laptop scenarios, first breach, earliest feasible date and zero ledger mutation. |
| BM-005 | Shared spaces | Correct ₱33,400 fund and ₱1,600 cycle gap. A viewer cannot discover private data through alternate paths. |
| BM-006 | Review PayLater imports | Duplicate prevention, unresolved dates, matched repayments, pending and confirmed credits on test files. |
| BM-007 | UI and release review | Golden images, accessible interactions, actual Android and iOS evidence, workflow tests and documented release blockers. |

Each card needs exact scope, dependencies, reuse decisions, failure cases and owner-visible evidence. Inspect for duplicate purposes, unused paths and hidden consumers before removing anything. Apply checks for the actual language. Separate passed, failed, blocked and unrun checks. Attach test output, affected paths, revision and independent review to each proposed change. Require owner approval before merging or publishing.

For the 0.9 workflow, check whether the project has adopted the current project rules. Review the changes before migrating. Include device and dataIntegrity evidence for mobile finance in addition to applicable source, automated tests, coverage, mutation, security, integration, performance, documentation, visual, accessibility, build, independent review and rollback evidence. Verify external references against the actual revision. Automated source analysis has limited language coverage.

## 10. AI Workspace trial

Save this file at the repository root as Budgetmates-Context.md. For branch-based work, include it in the approved project baseline so the new worktree can see it. Keep existing GOAL.md and cards. Use a new Chat for each distinct task and preview the selected mode. Only the first prompt is needed for the initial planning run.

### A. Plan the entire product • L5 Strategist

```text
Plan how to build the complete Budgetmates mobile app for Android and iOS. Read Budgetmates-Context.md, GOAL.md, README, docs/cards and project rules. Inspect the actual repository. Report missing sources. Treat this as a planning pass only.

Explain what users can safely spend until payday, when they can buy a want, its ongoing costs and its effect on private and shared goals. Trace one household journey. Reconcile BM-001 through BM-007 with actual files and tests. Mark each capability implemented, partial, missing or unverified with evidence. Identify duplicated logic, reuse opportunities, privacy risks, missing tools and unverified marketplace access.

Return a dependency-ordered roadmap, screen and data flows, minimal role assignments, proposed execution levels, exact checks and owner decisions. Demonstrate the January calculations for ₱2,800 available, the ₱350 reversal, the ₱4,000 preview, laptop financing and partial partner contributions. Distinguish cash deficits from buffer gaps. Keep sample worlds separate. End with the smallest useful next task and its acceptance criteria. Stop at the proposal. Leave files, external services and project settings unchanged.
```

### B. Local source audit • L0

```text
Scan this project for dead code
```

### C. Design trial • Product Designer

```text
Design an interactive mobile UI prototype for Budgetmates Home, purchase comparison and the return to Home. Follow Budgetmates-Context.md sections 4, 5 and 7. Use synthetic January data. Explain ₱2,800 until Jan 15, let me adjust the ₱4,000 purchase and compare the laptop in cash, saving first and installments. Show dated cash lows and buffer gaps. Preserve the ledger on cancel. Include an empty state, dark mode, accessible controls and reduced motion. Provide a working navigable preview.
```

### D. Guided implementation trial • after BM-001 is verified

```text
Implement BM-002 across the Budgetmates API and mobile Home screen using Budgetmates-Context.md and the existing financial engine. Reuse the existing payday endpoint and preserve the reference tests. Show ₱2,800 available on January 2, explain the January 15 cutoff, prompt for missing pay dates and label offline fixtures. Add contract and widget tests. Keep scope to BM-002. Propose file ownership and dependencies for approval first.
```

Use the guided decomposition option for D on a supported subscription setup. Review the plan and check the actual diff before approval. For BM-001, use the regular reviewed edit path for platform generation, lockfiles and manifests, which the scoped patch mode excludes. Record blocked checks honestly. Use Pilot.csv for matched direct and guided trials from the same commit. Measure elapsed time, owner effort, calls, recorded usage, corrections, acceptance and defects after seven days.
