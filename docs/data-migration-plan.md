# WizTravel → Local System: Data Extraction & Migration Plan

**Goal.** Get *your* operational data out of the vendor‑hosted WizTravel system (which we cannot
`mysqldump`) and into the clean‑room rebuild, using only **authorised, in‑product exports** plus
targeted read‑only capture. This plan maps every available export to a target table in
`schema/wiztravel_schema.sql` and defines the order and method of extraction.

> **Safety / footprint.** All steps below are reads or *your‑own‑data* exports. A few report/receipt
> generations write a **print‑log / transaction‑log** entry on the vendor system (not a data change,
> but not zero‑footprint). Nothing here creates, edits, deletes, emails, pays, or refunds business
> records. Run destructive‑looking buttons **never**. Confirm you're comfortable with the log
> entries before generating documents at scale.

> **Legal.** You're entitled to your own business and personal data (contract + GDPR portability).
> Before large‑scale automated extraction, check the vendor T&Cs for anti‑automation/scraping
> clauses; manual/in‑product exports are the safest route. See spec §12–13.

---

## 1. Extraction strategy (two complementary methods)

**Method A — Built‑in file exports (preferred).** WizTravel emits XLS/CSV/TXT/PDF from report and
list screens. These are the cleanest, highest‑fidelity source and are explicitly *your* data.

**Method B — Authorised read‑only page capture (fills gaps).** For entities without a direct export
(e.g. full booking sub‑records, traveller/passport data), capture the rendered list/detail pages
(GET) and parse the HTML tables — exactly the technique used to build the spec, now aimed at data
rather than structure. Never submit create/edit/delete/pay/send forms.

**Ordering.** Extract **lookups → suppliers → customers → holidays → holiday children → money →
diary/logs**, so foreign keys resolve as you load.

---

## 2. Export → target‑table map

Legend: **A** = built‑in export, **B** = read‑only page capture. "Screen" = where to trigger it.

### 2.1 Reference / lookup data (do first)
> **Status: DONE.** These were captured read-only in the earlier session and are already seeded in
> `schema/seeds.sql` (loads clean into MySQL 8). The table below records provenance; re-run only to
> refresh. (`car_hire_ins_offer` and `holiday_text_message` were empty at capture time.)

| Target table | Method | Screen / source |
|---|---|---|
| `agency` | B | Company Admin → Agency Setup (`agency.php`) list + each `agencyedit` |
| `app_user` | B | Company Admin → User Setup (`user.php`) list (+ `useredit` for level/agency) |
| `permission_level` | B | Company Admin → Level Setup (`level.php` + `leveledit`) |
| `title` | B | Company Admin → Title (`title.php`) |
| `source` | B | Company Admin → Source (`source.php`) |
| `holiday_type` | B | Company Admin → Holiday Type (`holidaytype.php`) |
| `country` | B | Company Admin → Countries (`country.php`, A–Z) |
| `crm_category` | B | Company Admin → CRM Categories (`crm.php`) |
| `airline` | B | Company Admin → Airlines (`airline.php`) |
| `airport` | B | Company Admin → Airport Codes (`airport.php`, large) |
| `bsp_category` | B | Company Admin → BSP Categories (`bspcategory.php`) |
| `car_type` | B | Company Admin → Car Hire Type (`cartype.php`) |
| `car_hire_ins_offer` | B | Company Admin → Car Hire Ins Offer (`carhireinsoffer.php`) |
| `money_in_analysis` | B | Company Admin → Money In Analysis (`moneyinanalysis.php`) |
| `money_out_analysis` | B | Company Admin → Money Out Analysis (`moneyoutanalysis.php`) |
| `letter_template` | B | Company Admin → Letters (`letter.php`) |
| `holiday_text_message` | B | Company Admin → holiday Text msgs (`holidaytextmessages.php`) |
| `letterhead` | B | Company Admin → Letterheads (`letterhead.php`) |
| `global_settings` | B | Company Admin → Global Default Settings (`globaldefaults.php`) |
| `pay_in_type` / `payout_type` / `vat_type` / `bonding` / `purchase_type` / `refund_type` | B | enumerate from the `<select>` options already captured in spec §7 (no dedicated admin list for some) |

### 2.2 Suppliers
| Target table | Method | Screen / source |
|---|---|---|
| `supplier` | B | Suppliers (`suppliers.php`, A–Z) → each `supplieredit.php?supplierid=` |
| `supplier_contact` | B | same supplier edit pages (contacts table) |

### 2.3 Customers & enquiries
| Target table | Method | Screen / source |
|---|---|---|
| `customer` | A/B | Mailshot **XLS "All Customers"** gives names/addresses/emails in bulk (A); enrich per‑record via `customerinfo.php?customerid=` (B) |
| `customer_crm` (M:N) | B | `customercrm.php?customerid=` checkbox state per customer |
| `customer_dp` (consent) | B | `customerdp.php?customerid=` |
| `enquiry` | A/B | Branch/Group **Enquiry Report** (A) + `enquiryfind.php` list (B) |

### 2.4 Holidays (bookings) & children
| Target table | Method | Screen / source |
|---|---|---|
| `holiday` | A/B | Branch Reports **Business Booked / Business by Dep. Date** (A) enumerate file numbers; `holidayedit.php?holidayno=` per file (B) |
| `holiday_supplier` | B | `holidayedit.php` suppliers table + `holidaycomm.php` (commission/VAT) |
| `holiday_flight` | B | `holidayedit.php` flights table |
| `holiday_accommodation` | B | `holidayedit.php` accommodation table |
| `holiday_traveller` | B | `holidayedit.php` travellers + `htfulledit.php?holidaytravellersid=` (passport/API/medical) |
| `holiday_car_hire` | B | `holidaycarhire.php?holidayid=` |
| `holiday_checklist` | B | `holidaychklist.php?holidayid=` |
| `holiday_note` | B | `holidaynotes.php?holidayid=` |

### 2.5 Money & BSP
| Target table | Method | Screen / source |
|---|---|---|
| `money_in` | A/B | Branch Reports **Daily Banking In / Analysis In / Money In Daily Totals** (A) for bulk; `moneyinview.php?holidayid=` per file (B) |
| `money_out` | A/B | Branch Reports **Analysis Out / Paid To Supplier / Payments Due By Supplier** (A); `moneyinfilehistory.php`→`filehistory.php` per file (B) |
| `bsp` | A/B | Branch Reports **BSP Report** (A); `bsplist.php` (B) |
| `refund` | B | `refunds.php` (verify current behaviour — manual says "to be updated") |

### 2.6 Operational / audit
| Target table | Method | Screen / source |
|---|---|---|
| `diary` | A/B | Daily Reports **Diary Report** (A); `diarylist*.php` (B) |
| `print_log` | B | `printlog.php?holidayid=` per file |
| `transaction_log` | A/B | Company Admin → Transaction Log **monthly Download** (A, per month); `transactionloglist.php` per file (B) |

### 2.7 Accounting reconciliation (validation, not primary load)
Use **Branch/Group Reports → MTD Downloads** (Sage 50 Cloud Receipts/Payments, Sage Business Cloud
Payments, QuickBooks Payments Comm.) over the full history to **cross‑check** migrated money‑in/out
totals against the vendor's own accounting exports. Prereqs (manual §29): agency Sage fields +
supplier `accountref` + `travelinsurance` flags must be set for these to populate.

---

## 3. Recommended extraction procedure

1. **Confirm rights & scope** (contract/GDPR; date range = full history).
2. **Pull all lookups (2.1)** — small, defines FKs and seeds the schema.
3. **Bulk customer + supplier exports** via Mailshot XLS and supplier pages.
4. **Enumerate holiday file numbers** from a wide Business‑Booked date range, then capture each
   `holidayedit.php?holidayno=` and its child screens.
5. **Money in/out/bsp** — bulk analysis reports for totals; per‑file `filehistory.php` for line detail.
6. **Diary, print log, transaction log.**
7. **Reconcile** against MTD/Sage exports and report totals; log discrepancies.
8. **Load** into `schema/wiztravel_schema.sql` via the staging approach in §4.

**Automation note.** Steps 3–6 can be scripted against an authorised session (same read‑only method
as the capture that built the spec), *if* T&Cs permit automated access. Otherwise do the bulk XLS
exports manually and let scripting handle only local parsing/loading. Either way: **GET/exports
only; no form submissions.**

---

## 4. Loading approach (local side)
1. Land each export in a `staging_*` table (raw columns as exported).
2. Transform → normalized tables in dependency order (lookups → parents → children).
3. Preserve original ids where possible (`legacy_id` column on each table) so cross‑references map
   cleanly and the migration is re‑runnable/idempotent.
4. Validate: row counts vs. source lists; financial totals vs. Analysis/MTD reports; referential
   integrity (no orphan FKs).
5. **PII handling.** Customer/traveller data includes passports, DOBs, emergency contacts and GDPR
   consent — store encrypted at rest, keep out of any public repo, and carry the `customer_dp`
   consent flags so marketing rules are enforced from day one.

---

## 5. What this recovers vs. what it can't
**Recovers:** all your customers, suppliers, bookings (+ sub‑records), receipts, payments, BSP,
enquiries, diary, and audit log — i.e. a full data migration — plus exact field formats and report
column semantics from the export files.

**Can't recover (and don't need for clean‑room):** the vendor's PHP source, internal SQL/stored
procedures, and exact PDF template markup. We reproduce document/report *outputs* by matching a
handful of **sample PDFs/exports** you download (see spec §8–9), not by copying their code.
