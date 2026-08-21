# WizTravel Rebuild — Architecture & Build Guide

Clean-room rebuild of the WizTravel travel-agency system as a system **we own and host**.
Read alongside `wiztravel-system-specification.md` (what to build), `data-migration-plan.md`
(getting the data), and `../schema/wiztravel_schema.sql` (the data model).

## 1. Principles
- **Clean-room.** Build from the behavioural spec + user manual only. Do **not** copy vendor PHP/SQL.
- **Data model first.** `schema/wiztravel_schema.sql` (47 tables) is the backbone; everything hangs off it.
- **Fix the legacy debt** while rebuilding: hashed passwords, RBAC, CSRF on all mutations, POST/DELETE
  semantics (no GET-triggered deletes), parameterised queries (no raw-SQL runner), PII encryption.
- **Functional parity, modern UX.** Match what each screen does; drop quirks like "add one line at a
  time" and table-based layouts.

## 2. Suggested stack (pick to match "our website")
The system is CRUD-heavy back-office with PDF/report/export generation and accounting integrations.
Any of these fit; choose by team familiarity:

| Layer | Option A (PHP-native) | Option B (Python) | Option C (JS/TS) |
|---|---|---|---|
| Framework | **Laravel** | **Django** | **NestJS + Next.js** |
| ORM/Migrations | Eloquent + migrations | Django ORM/migrations | Prisma/TypeORM |
| Auth/RBAC | Laravel Gates/Policies | Django auth + groups/perms | Nest Guards + CASL |
| PDF | dompdf / Snappy(wkhtmltopdf) | WeasyPrint | Puppeteer |
| XLS/CSV | Laravel Excel | openpyxl / pandas | exceljs |
| Queue (mailshots) | Laravel Queue + Horizon | Celery | BullMQ |

> Laravel maps most directly from the original PHP mental model and has first-class PDF/Excel/queue
> packages, so it's the path of least resistance — but the schema and spec are stack-agnostic.

## 3. Module map (spec → app modules)
Each becomes a resource controller/service + views, permission-gated by `permission_level`:

- **Auth & Session** — login (hashed pw + CSRF), optional concurrent-seat limit, idle timeout.
- **Customers** — search (`%` wildcard), record, CRM tags, GDPR consent, enquiries.
- **Bookings (Holiday)** — the core: header + child editors (suppliers, flights, accommodation,
  travellers/API, car hire, checklist, notes), commission/VAT, ATOL certificate, documents.
- **Money In / Receipts** — receipts + ATOL/Non-ATOL receipt PDFs + file financial history.
- **Money Out / Supplier Payments** — Continue→Calculate→Remittance→Pay Now flow, discounts, BSP pay run.
- **BSP** — IATA ticket entry + reconciliation.
- **Suppliers** — supplier + contacts (admin edit / front-office view).
- **Diary** — task lists (open/mine/completed).
- **Reports** — Daily, Branch, Group (~45 report types), Business House; PDF + XLS/CSV.
- **Mailshot / Group Mailshot** — audience builder honouring consent; outputs PDF labels / XLS / TXT (Eshot).
- **System Admin** — agency, users, permission levels, and all reference-data editors + global settings.
- **Integrations** — MTD exports (Sage 50 Cloud, Sage Business Cloud, QuickBooks).

## 4. Cross-cutting subsystems
- **RBAC** — map `permission_level.can_*` flags to policy checks; hide/disable nav accordingly.
- **Documents engine** — templated PDFs (Confirmation/Invoice, Tax Invoice, Statement, ATOL Cert,
  Receipts, Itinerary, letters…) driven by `global_settings` wording + `letterhead`; every render
  writes a `print_log` row (ATOL/compliance).
- **Audit** — auto-write `transaction_log` on every receipt/payment add/update/delete.
- **Reports engine** — parameterised queries per report; **do not** port `bespokequeries.php` (raw SQL) —
  offer saved/allow-listed reports instead.
- **Multi-agency** — scope all queries by `agency_id`; agency switch on the toolbar.
- **Money** — `DECIMAL(12,2)`, per-agency currency (AED default).

## 5. Domain rules to preserve (from manual)
- **Bonding** semantics (ABTA vs your ATOL; Package / Flight-Plus / Flight-only) drive the ATOL cert.
- **Confirmed/Ticketed default No** → feed "awaiting confirmation/ticket" Daily Reports lists.
- **Balance-due-weeks** (`balance_due_weeks`) drives balance reminders.
- **Business House** bookings → statement/credit-account workflows.
- **Traveller reuse** — "Find Traveller Info" copies stored passport/API details (see `person` table).
- **MTD prerequisites** — agency Sage fields + supplier `account_ref` + `travel_insurance` flags.

## 6. Suggested build order
1. **Schema + migrations** from `schema/wiztravel_schema.sql`; seed lookups (spec §7).
2. **Auth + RBAC + agency scoping** (foundation).
3. **Customers + Suppliers** (needed by bookings).
4. **Bookings core** + child editors.
5. **Money In/Out + BSP** + file financial history + audit log.
6. **Documents engine** (booking paperwork, receipts).
7. **Reports** (Daily → Branch → Group) + exports.
8. **Diary, Mailshot** (queue-backed).
9. **MTD/Sage/QuickBooks exports** (match sample files).
10. **Data migration** (per `data-migration-plan.md`) + reconciliation.

## 7. Validation
- Reconcile migrated totals against WizTravel's own Analysis/MTD exports.
- Compare each generated document/report against a **sample** pulled from the live system.
- Referential-integrity checks (no orphan FKs); row counts vs. source lists.

## 8. Open items that need live samples (Track 2, step 3)
To finalise these, capture read-only samples from the live system (coordinated separately):
`customerfound.php` results layout, `filehistory.php` totals page, refund workflow, mailshot output
files, and one sample of each document/report PDF. These refine exact columns/formatting; the model
and module design above do not block on them.
