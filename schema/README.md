# WizTravel rebuild — database schema & seeds

Clean-room relational model + reference-data seeds for the WizTravel rebuild.
Derived from the behavioural spec (`../docs/wiztravel-system-specification.md`) and the vendor
user manual. Contains **no vendor code**.

## Files
- `wiztravel_schema.sql` — 47-table schema (MySQL 8 / InnoDB, utf8mb4; Postgres notes inline).
  Every table carries `legacy_id` = the original WizTravel id, so migration is idempotent.
- `seeds.sql` — live reference/lookup data captured read-only (UTF-8). **23 tables populated,
  4,882 rows.** Lookups (source, title, holiday types, CRM categories, 248 countries, 412 airlines,
  ~4,000 airports, pay-in/payout/VAT/bonding/analysis/purchase/refund types), the full permission
  matrix (5 levels), 20 users mapped to level + home agency, both agencies (with `trading_name`,
  UAE country, corrected `ES Sport` branding, and Sage/MTD fields), **`global_settings`** (VAT 5%,
  balance-due 52 wks, conf/tickets due 14 days, receipt/invoice ATOL wording) and **`letterhead`**
  (9 rows). `letter_template` has 25 rows; 7 carry verbatim bodies (letters/disclaimers) from
  `docs/document-templates.md`, the rest are title-only computed documents. User rows use a disabled
  `password_hash` placeholder (`!disabled!`). Casing is faithful to source (see spec §7 casing note).
  Ordering: lookups → agency → permission_level → app_user → global_settings → letterhead →
  letter_template (FK subqueries resolve by `legacy_id`). **Load after the schema.**

## Load locally (MySQL 8)
```bash
mysql -e "CREATE DATABASE wiztravel CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
mysql wiztravel < wiztravel_schema.sql
mysql wiztravel < seeds.sql
```
Verified on MySQL 8.0.46: schema loads with **59 foreign keys**; seeds load with FK integrity intact.

## Notes
- `car_hire_ins_offer` and `holiday_text_message` seeded empty — the live lists had no rows at
  capture time (verify before go-live).
- Business/PII tables (customers, holidays, money, travellers) are intentionally **not** seeded here;
  populate them via `../docs/data-migration-plan.md` using authorised in-product exports, keeping the
  `legacy_id` mapping.
- When adopting a framework (e.g. Laravel), translate `wiztravel_schema.sql` into migrations and
  `seeds.sql` into seeders; the SQL is the source of truth.
