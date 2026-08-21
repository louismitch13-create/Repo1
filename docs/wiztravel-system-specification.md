# WizTravel System — Complete Functional & Technical Specification

> **Purpose of this document.** This is an exhaustive reverse‑engineering specification of the
> **WizTravel travel‑agency management system** as deployed at
> `https://exdubaed.wiztravel.co.uk/` (tenant: *Expat Sport Tourism FZCO*, currency **AED**).
> It is written so that an engineering team can **rebuild the entire system locally / on our own
> website** without needing further access to the live site. Every page, form, field, action,
> report, lookup table, workflow and inferred database entity that was discoverable has been
> catalogued here.
>
> **Source of truth.** Captured by authenticated, **strictly read‑only** inspection of the live
> system on 2026‑08‑21. Only HTTP `GET` requests and menu/navigation routing were used. **No
> business data was created, edited, deleted, sent, paid or refunded.** Destructive/side‑effecting
> endpoints (delete, logoff, email send, payment/refund processing, backup) were identified from
> the HTML and **deliberately not executed**.
>
> **How to read it.** Sections 1–4 give the platform, conventions and security model. Section 5 is
> a page‑by‑page functional spec grouped by module. Section 6 is the inferred data model. Section 7
> lists reference/lookup data. Sections 8–11 cover reports, documents, integrations and the full
> endpoint inventory. Section 12 gives rebuild recommendations, and Section 13 lists open items to
> verify (ideally by obtaining the original PHP source + MySQL dump).

---

## 1. Platform & Technology (observed)

| Aspect | Observation | Notes for rebuild |
|---|---|---|
| Server | nginx + **PHP 8.3.33** on **Plesk** (`X-Powered-By: PleskLin`) | Legacy PHP app, originally "© 2011 M.S.M (Tamworth) Ltd" |
| Markup | XHTML 1.0 Strict, table‑based layouts, per‑page `.css` | Very dated UI; safe to modernise |
| Database | Not directly visible, but field/param naming, `bespokequeries.php` (raw **SQL** runner) and integer surrogate keys strongly imply **MySQL/MariaDB** | Rebuild schema in Postgres/MySQL |
| Auth | Server‑side **PHP sessions** (`PHPSESSID` cookie), CSRF token on login, **single active session per user** enforced | See §3 |
| Client JS | Minimal: (a) `refreshsession.php` pinged every 10 min via XHR to keep session alive; (b) a "prevent Backspace/Delete navigation" handler | Replace with modern session handling |
| Money | All amounts in **AED**, formatted `AED169,260.00` | Multi‑currency not observed; currency tied to agency |
| Multi‑tenant | An **Agency** selector on the main menu (2 agencies: *Expat Sport Tourism FZCO / AED*, *Expat Sport Organization and Event Management LLC*); most data scoped by `agencyid` | First‑class concept — see §6 |
| WAF | nginx returns `403` to non‑browser User‑Agents | Not part of the app itself |

### 1.1 Global UI conventions
- Fixed **960px** header banner image (`images/imgheader.jpg`), left column content, footer with copyright + link to a **User Manual PDF** (`https://www.wiztravel.co.uk/downloads/WIZ-Manual.pdf`).
- Every internal page shows top‑right buttons: **Main Menu**, **Log Off** (`logoff.php?userid=<id>`), and a security warning to always log off before closing.
- Stylesheets referenced: `styleads001.css` (main), `styleindex.css` (login), `styleform2column.css`, plus per‑screen variants.

---

## 2. Application architecture & conventions

The app is a classic **one‑PHP‑file‑per‑screen** design. Understanding six recurring patterns explains ~90% of the system:

1. **POST‑routed menus.** Menu screens (main menu, `companyadmin.php`, `dailyreports.php`, `branchreports.php`, `mailshot.php`, etc.) render a `<form method="post">` full of submit buttons named `f1submit … fNsubmit`. Submitting a button POSTs back to the same page (or a hub), and the server `header("Location: …")` **redirects** to the target screen. The button *value* is the visible label. (In a rebuild these become normal links/routes.)
2. **`find` → `found` → `view`/`edit` flow.** Search screens (`customerfind.php`, `holidayfind.php`, `enquiryfind*.php`) collect criteria, POST to a results page (`customerfound.php`, list pages), which links to detail screens carrying an id in the query string (`?customerid=`, `?holidayid=` / `?holidayno=`, `?supplierid=`, …).
3. **List sorting & paging.** List screens accept `?column_name=<field>` to sort and `?start=<offset>` to page (server‑side offset paging). Alphabetical lists (suppliers, countries) accept `?pg=<A‑Z/0‑9>`.
4. **Print/report generation.** Detail screens have a **Documents** screen (`holidayreports.php`) and report menus whose buttons generate **PDF** (and some **XLS/CSV**) output; each print is written to a **print log** (`printlog.php`, `transactionlog.php`).
5. **Reference‑data editors.** System Admin screens are uniform CRUD lists (`<thing>.php` list → `<thing>add.php` / `<thing>edit.php?…id=`). Examples: `source.php`, `title.php`, `airline.php`, `country.php`, etc.
6. **Composite edit screens.** The Holiday edit screen (`holidayedit.php`) hosts many sub‑forms (suppliers, flights, accommodation, travellers, other info) each posting back with its own `fNsubmit`, using array inputs (`name="holidaysupplierid[]"`, `hsi[]`, `hai[]`) and per‑row hidden ids.

### 2.1 Naming heuristics used to infer the data model
- A query param `?xxxid=` almost always corresponds to a table `xxx` with PK `xxxid`.
- A `<select name="xxxid">` is a foreign key to lookup/entity `xxx`.
- A form field `name="col"` maps to column `col` on the table the form updates (form `action`).
- Per‑row hidden `name="xxxid" value="N"` inside repeated forms indicates a **one‑to‑many** child collection.

---

## 3. Authentication, session & authorization model

### 3.1 Login flow (`index.php`)
1. `GET index.php` renders the logon form and sets `PHPSESSID`. Hidden fields: `csrf_token` (32‑hex), `loginattempt=1`. Visible: `username`, `password`; submit `btnLogin`.
2. `POST index.php` with those fields → `302` to **`checkexistingsession.php?userid=<id>&username=<u>`**.
3. **Single‑session enforcement.** If the user already has a live session elsewhere, a *Logon Check* page asks *"You still have an active session on a different computer. Do you want to end that session and log on here?"* with:
   - **Yes** → `logofflogin.php?userid=<id>&username=<u>` (kills the other session, logs in here),
   - **No** → `index.php`.
   If no conflicting session exists, login proceeds straight to `mainmenu.php`.
4. Unauthorized access to any protected page returns a minimal *"You are not authorised to use this page"* page linking back to `index.php`.

### 3.2 Session keep‑alive & logout
- `refreshsession.php` — pinged by client XHR every 10 minutes to extend the session (implies a server‑side inactivity timeout).
- `logoff.php?userid=<id>` — explicit logout (present on every screen).
- `logofflogin.php` — force‑logout of a competing session then login.

### 3.3 Users (`user.php` / `useradd.php` / `useredit.php`)
User list columns: **User ID, username, Firstname, Surname, Edit**. User record fields:

| Field | Control | Meaning |
|---|---|---|
| `username` | text | login name |
| `passwd` | text | password (⚠ appears plain‑text in an admin form; **hash in rebuild**) |
| `titleid` | select → Title lookup | Mr/Mrs/… |
| `firstname`, `surname` | text | name |
| `initials` | text | user initials (used in logs/stamps) |
| `lettername` | text | signature name printed on letters |
| `levelid` | select → Level | permission level |
| `agencyid` | select → Agency | home agency |

### 3.4 Permission levels (`level.php` / `leveladd.php` / `leveledit.php`)
Levels list columns: **Level No, Level, Edit**. Seen levels: *Roaming Admin, Local Admin, Local User, Roaming User, Alan Level*.

A level is essentially a **feature‑flag matrix of Yes/No** toggles that map to main‑menu capabilities. The edit form exposes: `level` (name) plus **`btn1 … btn16`**, **`btn_r`**, and **`btnholidayids`** — each a Yes/No select. `btn1…btn16` correspond to the 16 main‑menu functions (see §4); `btnholidayids` gates the `holidayeditids.php` (re‑assign customer/user on a holiday) tool; `btn_r` is a further right (likely "roaming"/reports). **Rebuild as a role→permission map.**

**Confirmed permission matrix (captured):**

| Level (legacy id) | Granted rights |
|---|---|
| Roaming Admin (2) | **all 18** (full access) |
| Local Admin (3) | **all 18** (full access) |
| Local User (4) | Customers, Holidays, Suppliers View, Diary, Mailshot, BSP, Daily Reports, Business House |
| Roaming User (5) | Local User set **+** Branch Reports, `btn_r`, Reassign Holiday IDs (no BSP) |
| Alan Level (6) | Roaming set **+** Group Reports, Group Mailshot, Management Admin (no Company/Suppliers admin, no Supplier Payments/Refunds/Holiday‑IDs) |

The 20 users map to these levels + a home agency (all *Expat Sport Tourism FZCO* except `stuart.kirkham` → *Expat Sport Organization…*). Full seed in `schema/seeds.sql`.

> **Security debt to fix on rebuild:** plain‑text passwords in admin UI; CSRF only on login; a raw **SQL runner** (`bespokequeries.php`, see §5.14); GET‑based state‑changing links (deletes/logoff). Rebuild with hashed passwords, RBAC, CSRF on all mutations, POST/DELETE semantics, parameterised queries.

---

## 4. Main menu & navigation map (`mainmenu.php`)

The main menu is grouped into **Front Office**, **Back Office**, **System Admin**, plus a middle column, an **Agency** selector (POST `agencyid` → sets active agency in session), and a **Diary** entry. Each button `fN` routes to a landing page:

| Button | Label | Group | Routes to |
|---|---|---|---|
| f1 | Customers | Front Office | `customerfind.php` |
| f2 | Holidays | Front Office | `holidayfind.php` |
| f3 | Suppliers View | Front Office | `suppliersv.php` |
| f4 | Supplier Payments | Back Office | `moneyoutadd.php` |
| f5 | Mailshot | Back Office | `mailshot.php` |
| f6 | B S P | Back Office | `bsp.php` |
| f7 | Refunds | Back Office | `refunds.php` |
| f15 | Diary | Back Office | `diarylist.php?column_name=diarydate&comp=0` |
| f8 | Daily Reports | Middle | `dailyreports.php` |
| f9 | Management Admin | Middle | `managementadmin.php` |
| f10 | Business House | Middle | `businesshouse.php` |
| f11 | Branch Reports | Middle | `branchreports.php` |
| f12 | Company Admin | System Admin | `companyadmin.php` |
| f13 | Suppliers | System Admin | `suppliers.php` |
| f14 | Group Reports | System Admin | `groupreports.php` |
| f16 | Group Mailshot | System Admin | `groupmailshot.php` |
| f20 | `'''` (tiny button) | System Admin | *(unlabelled/spare; not exercised)* |

> The visibility of each button is governed by the caller's permission **level** (`btn1…btn16`, §3.4).

---

## 5. Functional specification — module by module

Notation: **Fields** are `name` (control type) — meaning. **⚠** marks a state‑changing action that was **not** executed during capture.

### 5.1 Customers

**Find (`customerfind.php`)** — several independent search forms:
- By **surname + postcode** → `customerfound.php?column_name=firstname` (hidden `sid=1`).
- By **phone** (`phone`) → `customerfind.php` (`f4submit` "Find Phone").
- By **company name** (`companyname`) → `customerfound.php?column_name=companyname` (`sid=2`).
- **Find Enquiry** by surname → `enquiryfindsurname.php` (hidden `column_name=enquiryno`).
- **Find Last** (`sid=4`) → most recently used customer.

Search supports the SQL‑style **`%` wildcard** in the surname field (`%smith`, `sm%th`, `smith%`, or `%` alone for all), optionally narrowed by postcode. *"Always check first to avoid duplicate customers."* (vendor manual).

**Results (`customerfound.php`)** — sortable/paged customer list (**confirmed by capture**). Columns: **Select | Surname | First Name | Company | Address Line 1 | Post Code | Home Phone**. Sort via `?column_name=` (surname, firstname, companyname, address1, postcode, homephone); page via `?start=`; the search terms (`surname, postcode, sid`) are preserved in the query string. The **Select** cell opens the customer record (`customerinfo.php?customerid=`); the page also has a **New Customer** link → `customeradd.php`.

**New customer (`customeradd.php`)** — blank create form (**confirmed by capture**); same fields as `customerinfo.php` (surname, firstname, middlename, companyname, `titleid`, address1/2, town, county, postcode, homephone, mobilephone, workphone, email, letterstart, profile). Marketing opt-in flags (`mailpost/maile/mailtxt`) are set on the edit screen after creation. Submit creates the record; **Update Customer** thereafter.

**Customer record (`customerinfo.php?customerid=`)** — the master customer screen. Fields:
`surname, firstname, middlename, titleid(→Title), companyname, address1, address2, town, county, postcode, homephone, mobilephone, workphone, email, mailpost(Y/N), maile(Y/N), mailtxt(Y/N)` (marketing‑channel opt‑ins), `letterstart` (letter salutation), `profile` (textarea), hidden `cholidaytypeid`. Submit **Update Customer** (`f1submit`). Two embedded tables list the customer's holidays (**Select | File No | Departure Date | Destination | Cost**) — current and past.
- Links out to: **CRM** (`customercrm.php`), **Data Protection/GDPR** (`customerdp.php`), **Add Enquiry** (`enquiryadd.php`), **Add Holiday** (`holidayadd.php`).

**Customer CRM (`customercrm.php?customerid=`)** — many‑to‑many tagging of the customer against **CRM Categories** (checkbox list `check_list[]`, hidden `customerid`), submit **Update CRM** (`f1submit`). Categories are the `crm` lookup (§7).

**Customer Data Protection (`customerdp.php?customerid=&gdpr=`)** — consent record:
`dpmarketing(Y/N)`, `dpmethodm` (Email/Letter/Phone/Text/Verbal), `dpmarketingdate`, `dpstatistical(Y/N)`, `dpmethods`, `dpstatisticaldate`. Submit **Update** (`f1submit`).

### 5.2 Enquiries

**Add (`enquiryadd.php?customerid=`)** — pre‑booking enquiry:
`travellernames(textarea), adults, children, infants, traveldate, duration, detailscustomer(textarea), detailsagent(textarea), holidaycost, destination`, hidden `customerid`,`spare1..3`. Submit **Add Enquiry** (`f1submit`).

**Find (`enquiryfind.php`)** and **per‑customer (`enquiryfindcustomer.php?customerid=`)** — list columns: **Select | Enquiry No | Enquiry Date | Customer | Departure Date | Details | User | Conv.** (`Conv.` = converted‑to‑booking flag). Sortable via `?column_name=`. Also `enquiryfindsurname.php` (search by surname).

### 5.3 Holidays / Bookings (core module)

A **Holiday** = a customer booking (a.k.a. "File No"). It aggregates suppliers, flights, accommodation, travellers, money in/out, documents, checklist and notes.

**Find (`holidayfind.php`)** — search by: `holidayno`; `departuredate`; traveller `tsurname`+`tinitial`; `supplierid`; `departuredate1`+`airline`; `countryid`. Results table: **Select | File No | Customer | Destination**.

**Add (`holidayadd.php?customerid=`)** — create booking:
`holidaytypeid(→HolidayType), sourceid(→Source), departuredate, bondingid(→Bonding), paxnum, welcomehome(Y/N), countryid(→Country), orderno, destination, duration`, hidden `customerid`. Submit **Add Holiday** (`f1submit`).

**Edit (`holidayedit.php?holidayno=` / `?holidayid=`)** — the composite booking screen. Header shows **Total Holiday Cost / Total Paid / Balance To Pay / Balance Due By**. Sub‑sections:

- **Holiday details** (`f1submit` Update Holiday): `datebooked, holidaytypeid, sourceid, departuredate, bondingid, paxnum, welcomehome, countryid, orderno, destination, bdwks (balance‑due weeks), duration, bizhse (Business House Y/N), cancelledholiday`; hidden `holidayid, customerid, holidayno`. **`cancelledholiday` is a 3‑state field: `0` = No, `1` = Yes‑Autobalance, `2` = Yes‑Query** (confirmed — the two cancelled states differ in how the outstanding balance is handled).
- **Suppliers on holiday** (`#hol-sup`; per‑row forms). Each row (entity **holidaysupplier**): `supplierid(→Supplier), bookingref, cost, confirmed(Y/N), ticketed(Y/N)`; **Update** (`f3submit`) / **Add** (`f2submit`); row **Delete** → `hsdelete.php` ⚠. Table: **Supplier | Booking Reference | Cost | Confirmed | Ticketed | Action | Delete**.
- **Flights** (`#hol-flt`, `f4submit` Add). Entity **holidayflight**: `from, to, airline, flightno, flightdate, departuretime, arrivaltime, checkintime, class, baggage, seats, lnd, printorder`. Table cols: **From | To | AL | Flt No | Date | Dep | Arr | Chk in | Cl | Bags | Seats | LND | Pri**.
- **Accommodation** (`#hol-accom`; per‑row). Entity **holidayaccommodation**: `accdestination, accname, accdate<ID>, accnights, accroom, accprintorder`; **Update** (`f7submit`) / **Add** (`f6submit`); Delete → `hadelete.php` ⚠.
- **Travellers** (`#hol-trav`; per‑row). Entity **holidaytravellers**: `httitleid(→Title), htfirstname, htmiddlename, htsurname, dateofbirth<ID>`; **Update** (`f9submit`) / **Add** (`f8submit`); Delete → `htdelete.php` ⚠; **More** → `htfulledit.php` (full traveller/passport/API/medical record).
- **Other info** (`#hol-oinfo`, `f10submit`): `otherdetails` (textarea).

**Traveller full edit (`htfulledit.php?holidaytravellersid=`)** — extended per‑traveller record (**for API/passenger data & special assistance**): `titleid, firstname, middlename, surname, dateofbirth, passportno, placeofissue, issuedate, expirydate, nationality, placeofbirth, occupation, emergencycontact, emergencyrelationship, emergencyphone, inscompany, inspolicyno, insemergencycontact, insemergencyphone, requireoxygen(Y/N), requiredialysis(Y/N), requireelectricalmedical(Y/N), requiresharps(Y/N), requirewheelchair(Y/N), notes`. Buttons: **Update**, **Return To Holiday**, **Find Traveller Info** (reuse a person's stored details).

**Re‑assign IDs (`holidayeditids.php?holidayid=`)** — admin tool (gated by `btnholidayids`) to change a holiday's `customerid` and owning `userid`.

**Commissions (`holidaycomm.php?holidayid=`)** — per‑supplier commission on the file. Per row (entity **holidaysupplier**, commission fields): `hscommrate, commvalue, hsvatrate, hsvatvalue`; **Update** (`f1submit`) / **Print** (`f2submit`, self‑billing invoice). Table: **Supplier | Booking Ref | Cost | Comm Rate | Comm Value | VAT Rate | VAT Value | Update | Self Billing**, with a **Totals** row.

**Supplier entry dates (`holidaysupplierdateedit.php?holidayid=`)** — edit each supplier line's `entrydate<ID>`. Table: **Entry Date | Supplier | Booking Ref | Cost | Update**.

**ATOL certificate (`holidayatolcert.php?holidayid=`)** — mark which supplier lines and accommodation are ATOL‑protected: `bondingid`, arrays `hsi[]/holidaysupplierid[]/ATOL[]`, `hai[]/holidayaccomodationid[]/holidaysupplieridacc[]`; **Update** (`f1submit`); **ATOL Certificate** (`f2submit`, prints the certificate). Tables show suppliers, flights, accommodation with an ATOL flag.

**API info (`holidayapiinfo.php?holidayid=`)** — read view of Advance Passenger Info for all travellers: **Name | Date of Birth | Passport No | Issue Date | Expiry Date | Place of Issue | Insurance Co | Policy No | Emergency Contact Ins | Emergency Phone Ins**.

**Car hire (`holidaycarhire.php?holidayid=`)** — entity **holidaycarhire**: `pickupdate, pickuptime, dropoffdate, dropofftime, pickuppoint, dropoffpoint, cartypeid(→CarType), doors, seats, auto(Y/N), aircon(Y/N), convertible(Y/N), carhireinsofferid(→CarHireInsOffer), notes`; **Add Car Hire** (`f1submit`); Delete ⚠. Table: **Pickup Date | Time | Dropoff Date | Time | Car Type | More | Delete**.

**Checklist (`holidaychklist.php?holidayid=`)** — pre‑travel checklist (all Y/N): `chkins, chkpassbc, chkpassbs, chkpassother, chkvisa, chkticketscollected, docssigned, apisubmitted, seatesprebooked`; **Update**.

**Notes (`holidaynotes.php?holidayid=`)** — append‑only notes: `holidaynote` (textarea) + **Add Note**. Table: **Date | Time | User | Note**.

**Documents (`holidayreports.php?holidayid=`)** — generates booking paperwork (PDF). Buttons: Confirmation/Invoice, Credit Note, Statement, File Front, Hotel Voucher, TOD, Booking Authorisation, Insurance Disclaimer, USA Disclaimer, Itinerary, Confirmation (Overseas Paid / UK Paid), Tickets Ready, Tickets Posted, Welcome Home, Operator Changed, Customer Complaint, Cancellation, Balance Reminder, Final Demand, Letterhead, **Tax Invoice** (`hchklist`). `supplierid` select scopes some documents. Every generated doc is written to the **print log**.

**Print log (`printlog.php?holidayid=`)** — **Holiday No | Report Name | Print Date | User**.

### 5.4 Money In / Customer Receipts

**New receipt (`moneyinadd.php?holidayid=`)** — entity **moneyin**: `receiptdate, payref, supplierid(→Supplier, which cost line), receiptamount, payintypeid(→pay‑in type), moneyinanalysisid(→MoneyInAnalysis)`; **Add** (`f1submit`), **Update Ref/Date** (`f6/f5submit`), print **ATOL Receipt / NON ATOL Receipt** (`f3/f4submit`). Balance table: **Holiday No | Supplier | Cost | Receipts | Balance**.
- **Pay‑in types** (payintypeid): AMEX, BACS, Bill Payment, Cash, CC (Direct), Cheque, Credit Card, Debit Card, Direct Debit, Gift Vouchers, Int Transfer, Tokens.

**Receipts view (`moneyinview.php?holidayid=&printid=`)** — **Receipt No | Date | Supplier | Amount | Payment Type | Analysis | user | ATOL | Non ATOL**.

**File history (`moneyinfilehistory.php?holidayno=` → `filehistory.php`)** — full financial picture of a file: totals (**Total Holiday Cost | Total Receipts | Total Gross Payments | Total Commission | Total VAT | Total Net**) + supplier costs, receipts, and payments tables. `f1submit` **Supplier Totals** (confirmed: this generates a one‑page **PDF** summary; the on‑screen HTML history lives on `moneyinfilehistory.php`).

### 5.5 Money Out / Supplier Payments

**Standard payment (`moneyoutadd.php`)** — entity **moneyout**: `moneyoutdate, supplierid, chequeno, moneyoutanalysisid(→MoneyOutAnalysis), payouttypeid(→PayoutType)`; **Continue** (`f1submit`) leads to allocation against holiday supplier lines. **Payment flow (from manual):** *Continue* → amend Gross/Commission/VAT and tick the supplier rows to pay → **Calculate** → review net‑to‑supplier → optional **Remittance** (must be printed *before* paying) → **Pay Now** commits the payout ⚠. An in‑page **Back** button preserves entered data (the browser back button does not).
**With discounts (`moneyoutadddiscounts.php`)** — same as above with discount handling.
**Manual/misc payment (`moneyoutmp.php`)** — `moneyoutdate, chequeno, holidayno, gross, commission, vat, supplierid, vatinput, payouttypeid, moneyoutanalysisid, vattypeid`.
**BSP payment run (`moneyoutbsp.php`)** — pay BSP for a date range: `startdate, enddate, supplierid, payouttypeid, paydate, moneyoutanalysisid`; **Pay BSP** ⚠.
- **Payout types** (payouttypeid): ACAS, Account, BACS, BSP, CAPS, CC Direct, Cheque, Credit Card, Debit Card, Direct Debit, Off Shore Account, Refund Cheque, SPS, Tokens.

### 5.6 BSP (airline billing settlement plan)

**BSP entry (`bsp.php`)** — `bspdate, purchasetypeid, holidayno, bspcategoryid(→BSPCategory), bspcommrate, grossamount, ticketno, bsptax, airline, bspcommvalue, netpayable`, hidden `holidayid`; **Calculate** (`f1submit`).
**BSP list (`bsplist.php?column_name=bspdate`)** — **Select | Date | File No | Ticket No | Gross**.

### 5.7 Refunds
**`refunds.php`** — refund **to/from** a party: `refundtypeid` (**0** = Select, **1** = Supplier, **2** = Customer — confirmed), `holidayno`; **Submit** (`f1submit`) ⚠ initiates a refund workflow — **not executed**. The manual explicitly notes the refunds screen is *"to be updated"*, so treat this feature as evolving and **verify the current post‑submit workflow before modelling it**.

### 5.8 Suppliers

**List** — **`suppliers.php`** (System Admin, Edit) and **`suppliersv.php`** (Front Office, read‑only View). A–Z / 0–9 pager `?pg=`. Columns: **Supplier | Town | Post Code | Phone | Edit/View**.

**Add (`supplieradd.php`)** / **Edit (`supplieredit.php?supplierid=`)** — entity **supplier**:
`supplier (name), phone, fax, email, website, address1, address2, town, county, postcode, country, bondingno, commrate, payouttypeid(→PayoutType), agencyagreement(Y/N), vattypeid(→VatType), accountref (accounting ref), travelinsurance(Y/N), suppliernotes(textarea)`; **Update**.
- **Supplier contacts** (child, entity **suppliercontacts**; on the same edit screen): `contactname, contactposition, contactphone, contactemail, contactfax`; **Update** (`f3submit`) / **Add** (`f2submit`); Delete → `suppliercontactsdelete.php` ⚠. Table: **Contact Name | Position | Phone | Email | Fax | Update | Delete**.

**View (`supplierview.php?supplierid=`)** — read‑only supplier + contacts + notes.

### 5.9 Diary / Tasks

**Lists** — `diarylist.php` (all open), `diarylistuser.php` (current user), `diarylistcompleted.php` (completed). Columns: **Diary Date | User | Holiday No | Diary Entry | Mark Completed | Edit**. Sort via `?column_name=`, filter `?comp=0/1`.
**Add (`diaryadd.php`)** / **Edit (`diaryedit.php?diaryid=`)** — entity **diary**: `diarydate, userid(→User), holidayid(→Holiday), complete(Y/N), diaryentry(textarea)`.
`diarydeletecompleted.php` ⚠ bulk‑clears completed items.

### 5.10 Daily Reports (`dailyreports.php`)
Operational to‑do reports over a date range (`startdate, enddate`, `reporttypeid` = booked/departure). Buttons: Balances Due, Confirmations Due, Tickets Due, Tickets Not Collected, Welcome Home, Daily Banking In, Pre Balance Reminder, Diary Report, Business Booked (current user), Traveller Age Report, Return Travel Contact, Documents Not Returned, API To Do, Prebooked Seats To Do, Passports To Do, Visas To Do.

### 5.11 Branch Reports (`branchreports.php`) & Group Reports (`groupreports.php`)
Financial/management reports (PDF/XLS) with filters `reporttypeid(PDF/XLS)`, `startdate, enddate`, `payouttypeid`, `supplierid`, `userid`, `destination` (Group adds `agencyid` incl. *All Agencies*). ~45 report types incl.: Daily Banking In; Analysis In / Out (+ Summary, By Supplier, By Payout Type, Direct Payments); VAT By Type; Business Booked (+ for User, by Supplier, by Departure/Dep. Date, TTA variants); Commissions Earned (+ for User, when/if Supplier Paid); By Supplier (booked / departure); Payments Due By Supplier (+ All); Cash Held; File Check; ATOL Totals (booked/departure); TTA Report / Schedule (XLS); Holiday Type Summary; Source Summary; Money In Daily Totals; Cashflow Forecast; Booked By Destination; Paid To Supplier; Enquiry Report; Customer Total Spend; Country Summary / Detail; Cancelled Bookings; Non Flight Package. **Group Reports** also hosts a hidden link to **Bespoke Queries** (§5.14).

### 5.12 Business House (`businesshouse.php`)
Corporate/credit‑account customers ("business house" flag on holidays). Inputs `companyname, statementdate, startdate`. Buttons: **Statement**, **Balance List**, **Statement CSV**, **BH Bookings**, **BH summary**.

### 5.13 Management Admin (`managementadmin.php`)
Quick file lookups by `holidayno`: **Receipts**, **Payments**, **File History**.

### 5.14 Bespoke Queries (`bespokequeries.php`)  ⚠ SECURITY
A power‑user screen (reached from Group Reports) with a single `querysyntax` textarea labelled **"SQL Code"** and **Submit** — i.e. it **executes arbitrary SQL** against the database. **Do not reproduce as‑is.** If a "custom report" capability is needed in the rebuild, implement a safe, allow‑listed query builder or saved parameterised reports, never raw SQL execution from the browser.

### 5.15 Mailshot (`mailshot.php`) & Group Mailshot (`groupmailshot.php`)  ⚠ sends email
Audience‑builder for marketing campaigns. Filters: `reporttypeid`, `startdate, enddate, costpp, holidaytypeid, supplierid, countryid, crmcategoryid`. **Output format = `reporttypeid`:** **1 = PDF** (address labels), **2 = XLS** (names, addresses, emails), **3 = TXT** (email addresses formatted for "Eshot"), plus a 4th option (unconfirmed). Segments: All Customers; Booked Between (Cost pp / Holiday Type / Supplier / Country); Departed Between (Cost pp / Holiday Type / Supplier); CRM; Enquired not Booked. Respects the DP/GDPR consent flags (§5.1). **Not executed** during capture.

---

## 6. Inferred data model

Primary keys follow `<entity>id`. Relationships inferred from foreign‑key selects and id params. (Exact column types/nullability require the DB dump — see §13.)

### 6.1 Core entities
- **agency** (`agencyid`): name, currency (`identifier`, AED), phone, fax, email, website, address1/2, town, county, postcode, country, vat_no (`vatno`, e.g. TRN 100477813800003), bonding/bonding_id, atol_no, atol_name, text_name (SMS sender), caa_cert_email, receipt_footer (T&Cs), **Sage/MTD fields**: receipt_acc_ref, receipt_nominal_code, receipt_tax_code, payment_nominal_code, payment_tax_code, payment_ins_code, comm_account_ref, comm_sup_nominal, comm_ins_nominal, comm_mup_nominal — tenant scope for most tables. *(Full field set confirmed from `agencyedit.php`.)*
- **user** (`userid`): username, passwd(hash), titleid→title, firstname, surname, initials, lettername, levelid→level, agencyid→agency.
- **level** (`levelid`): level (name), btn1..btn16, btn_r, btnholidayids (Yes/No capability flags).
- **customer** (`customerid`): titleid→title, firstname, middlename, surname, companyname, address1/2, town, county, postcode, homephone, mobilephone, workphone, email, mailpost, maile, mailtxt, letterstart, profile, agencyid.
- **customerdp** (customer ↔ consent, 1:1 or 1:n): customerid, dpmarketing, dpmethodm, dpmarketingdate, dpstatistical, dpmethods, dpstatisticaldate.
- **customercrm** (customer ↔ crmcategory, M:N): customerid, crmcategoryid.
- **enquiry** (`enquiryid`, "Enquiry No"): customerid→customer, enquirydate, travellernames, adults, children, infants, traveldate, duration, detailscustomer, detailsagent, holidaycost, destination, userid→user, converted(flag).
- **holiday** (`holidayid`, a.k.a. `holidayno`/"File No"): customerid→customer, userid→user, agencyid, holidaytypeid→holidaytype, sourceid→source, countryid→country, bondingid→bonding, datebooked, departuredate, duration, paxnum, destination, orderno, welcomehome, bdwks, bizhse (business‑house), cancelledholiday(0/1/2), otherdetails.

### 6.2 Holiday child collections (1‑to‑many on holidayid)
- **holidaysupplier** (`holidaysupplierid`): holidayid, supplierid→supplier, bookingref, cost, confirmed, ticketed, entrydate, ATOL(flag), hscommrate, commvalue, hsvatrate, hsvatvalue. (Drives commission, ATOL, supplier dates.)
- **holidayflight**: holidayid, from, to, airline, flightno, flightdate, departuretime, arrivaltime, checkintime, class, baggage, seats, lnd, printorder.
- **holidayaccommodation** (`holidayaccomodationid`): holidayid, accdestination, accname, accdate, accnights, accroom, accprintorder, (link to supplier via `holidaysupplieridacc`).
- **holidaytravellers** (`holidaytravellersid`): holidayid, titleid→title, firstname, middlename, surname, dateofbirth, + full record (passportno, placeofissue, issuedate, expirydate, nationality, placeofbirth, occupation, emergencycontact/relationship/phone, inscompany, inspolicyno, insemergencycontact/phone, requireoxygen/dialysis/electricalmedical/sharps/wheelchair, notes).
- **holidaycarhire**: holidayid, pickup/ dropoff date/time/point, cartypeid→cartype, doors, seats, auto, aircon, convertible, carhireinsofferid→carhireinsoffer, notes.
- **holidaychecklist**: holidayid, chkins, chkpassbc, chkpassbs, chkpassother, chkvisa, chkticketscollected, docssigned, apisubmitted, seatesprebooked.
- **holidaynote**: holidayid, datetime, userid→user, note.

### 6.3 Financial entities
- **moneyin** (`moneyinid`): holidayid, supplierid (cost line), receiptdate, payref, receiptamount, payintypeid→payintype, moneyinanalysisid→moneyinanalysis, userid, atol(flag), printid.
- **moneyout** (`moneyoutid`): holidayid/holidayno, supplierid, moneyoutdate, chequeno, gross, commission, vat, vattypeid→vattype, payouttypeid→payouttype, moneyoutanalysisid→moneyoutanalysis, discount(fields on the discounts variant).
- **bsp** (`bspid`): holidayid, bspdate, purchasetypeid, bspcategoryid→bspcategory, bspcommrate, grossamount, ticketno, bsptax, airline, bspcommvalue, netpayable.
- **refund**: holidayid/holidayno, refundtypeid, … (workflow not fully captured).

### 6.4 Supplier entities
- **supplier** (`supplierid`): supplier(name), phone, fax, email, website, address1/2, town, county, postcode, country, bondingno, commrate, payouttypeid→payouttype, agencyagreement, vattypeid→vattype, accountref, travelinsurance, suppliernotes, agencyid.
- **suppliercontacts** (`suppliercontactsid`): supplierid, contactname, contactposition, contactphone, contactemail, contactfax.

### 6.5 Operational / system
- **diary** (`diaryid`): diarydate, userid→user, holidayid→holiday, complete, diaryentry.
- **printlog**: holidayid, reportname, printdate, userid.
- **transactionlog**: financial transaction audit (queried by holiday id and by month).
- **globalsettings** (`globalsettingsid`=1): vatrate, bdwksdefault, rptconfduedays, rptticketsduedays, receiptwordingatol, receiptwordingabta, invoicewordingatol (document boilerplate & defaults).
- **letterhead** (`letterheadid`): per‑document letterhead style (None/Standard/Logo‑Banner/Logo‑Left) + topmargin.

### 6.6 Lookup tables (reference data — §7)
`title`, `source`, `holidaytype`, `country`, `crmcategory (crm)`, `airline`, `airport`, `bonding`, `bspcategory`, `cartype`, `carhireinsoffer`, `payintype`, `payouttype`, `vattype`, `moneyinanalysis`, `moneyoutanalysis`, `letter`, `holidaytextmessages`, `purchasetype`, `refundtype`.

### 6.7 Entity‑relationship summary
```
agency 1─* user ; agency 1─* customer ; agency 1─* supplier ; agency 1─* holiday
level 1─* user
customer 1─* enquiry ; customer 1─* holiday ; customer 1─1 customerdp ; customer *─* crmcategory (customercrm)
holiday 1─* holidaysupplier ; 1─* holidayflight ; 1─* holidayaccommodation ;
        1─* holidaytravellers ; 0/1 holidaycarhire ; 1─1 holidaychecklist ; 1─* holidaynote ;
        1─* moneyin ; 1─* moneyout ; 1─* bsp ; 1─* diary ; 1─* printlog
supplier 1─* suppliercontacts ; supplier 1─* holidaysupplier ; supplier 1─* moneyin/moneyout
```

---

## 7. Reference / lookup data (captured enumerations)

These populate the `<select>`s throughout and should be seeded in the rebuild.

- **Title** (10): Mr, Mrs, Ms, Miss, Dr, Sir, Rt Hon, **, Mast, Mr & Mrs.
- **Source** (~14): booking source channels (values 1–14).
- **Holiday Type** (38): Abu Dhabi F1, Accommodation, Asia Cup, Australian Grand Prix, Boxing, Champions Trophy, Concert, Cricket, Cricket World Cup, Dubai 7s (Supporters/Team), Dubai Desert Classic, Dubai Tennis, Dubai World Cup, Euroleague, Fifa World Cup, Flights, Football, General Holiday, Guinness Six Nations, Hong Kong Sevens, Icc T20 World Cup, Ilt20, Incentive Travel, Insurance, Lions Tour, Monaco Grand Prix, Motogp, Nhl, Nba, Olympics, Rugby Clubs, School Tour, Sponsorship, Tennis, Ufc, Visas. *(Sports‑travel focused.)*
- **CRM Category** (34): Abu Dhabi, Asia Cup, Asian Cup, Champions Trophy, Corporate, Cricket World Cup, Dubai, Dubai 7s (Supporter/Team), Dubai Duty Free, Dubai World Cup, Experiences, F1, Fifa World Cup, Golf, Hnw Individual, Hospitality, Ilt20, Incentive, India, Ipl, Lions Tour, Nba, Premier League, Rugby World Cup, Saudi Arabia, Sponsorship, Tennis, Tour Operator, Uefa Champions League, Ufc, Uk, Usa, Vip Corporate.

> **Casing note (data quality).** The acronym casing above is reproduced **exactly as stored in the live vendor system** (`Ufc`, `Nba`, `Nhl`, `Icc T20 World Cup`, `Motogp`, `Ilt20`, `Hnw Individual`, `Ipl`, `Uefa Champions League`, `Vip Corporate`, `Uk`, `Usa`; likewise `B2b Tour Operator`, `Linkedin`, `Mastercard/visa` in Source/analysis). Verified against the live `holidaytype.php` / `crm.php` / `source.php` `<option>` text — i.e. the flattening exists in the **vendor's data**, not in extraction. `schema/seeds.sql` reproduces these faithfully. If proper acronym casing is wanted on customer-facing output, treat it as a deliberate data-normalisation step in the rebuild (not done here, to keep seeds faithful to source).
- **Country** (~249): full ISO country list.
- **Airline** (large) & **Airport** (very large, ~789 KB list) — code + name lookups.
- **Pay‑in types** (12): AMEX, BACS, Bill Payment, Cash, CC (Direct), Cheque, Credit Card, Debit Card, Direct Debit, Gift Vouchers, Int Transfer, Tokens.
- **Payout types** (14–15): ACAS, Account, BACS, BSP, CAPS, CC Direct, Cheque, Credit Card, Debit Card, Direct Debit, Off Shore Account, Refund Cheque, SPS, Tokens.
- **Money In Analysis** / **Money Out Analysis** — GL/analysis codes (editable lists).
- **VAT types** (3–4) — used on supplier & money‑out.
- **Bonding** (~7): ATOL/ABTA/TTA bonding schemes.
- **BSP Category** (4), **Purchase type** (BSP, 5), **Refund type** (3).
- **Car Type** (7) & **Car Hire Ins Offer** — car‑hire lookups.
- **Letter** — named letter templates; **Holiday Text Messages** — named SMS templates; **Letterhead** styles (None/Standard/Logo‑Banner/Logo‑Left).
- **Agency** (2): *Expat Sport Tourism FZCO / AED*, *Expat Sport Organization and Event Management LLC*.
- **Users** (~21 incl. referral/aggregate pseudo‑users) and **Levels** (Roaming Admin, Local Admin, Local User, Roaming User, Alan Level).

---

## 8. Documents & printed outputs (PDF unless noted)
Booking docs (`holidayreports.php`): Confirmation/Invoice, Tax Invoice, Credit Note, Statement, File Front, Hotel Voucher, TOD, Booking Authorisation, Itinerary, Insurance Disclaimer, USA Disclaimer, Confirmation (Overseas/UK Paid), Tickets Ready/Posted, Welcome Home, Operator Changed, Customer Complaint, Cancellation, Balance Reminder, Final Demand, Letterhead. Receipts (`moneyinadd.php`): ATOL / NON‑ATOL receipt. ATOL certificate (`holidayatolcert.php`). Self‑billing commission invoice (`holidaycomm.php`). All prints logged in `printlog` / `transactionlog`. Wording/letterheads come from `globalsettings` + `letterhead`. **The reusable template wording for these documents (letter bodies, disclaimers, T&Cs) is captured in `docs/document-templates.md`** (extracted from sample PDFs; the 25 `letter_template` rows carry titles only, so these are the wording source).

## 9. Reports catalogue
See §5.10 (Daily), §5.11 (Branch/Group ~45 financial reports), §5.12 (Business House). Output formats: on‑screen, **PDF**, **XLS/CSV** (TTA Schedule XLS, Statement CSV, Group XLS).

## 10. Accounting / external integrations (`mtdbranch.php`, `mtdgroup.php`)
"Making Tax Digital"/export bridge producing files for external accounting:
- **Sage 50 Cloud** — Receipts, Payments.
- **Sage Business Cloud** — Payments.
- **QuickBooks** — Payments (Commission).
Filters: `agencyid` (group), `startdate, enddate`. (Several buttons unlabeled/spare.) Also `transactionlog.php` monthly download.

## 11. Complete endpoint inventory

**Captured (read‑only) — page types (57):** `index.php, mainmenu.php, cookiepolicy.php, customerfind.php, customerfound.php, customeradd.php, customerinfo.php, customercrm.php, customerdp.php, enquiryadd.php, enquiryfind.php, enquiryfindcustomer.php, holidayfind.php, holidayadd.php, holidayedit.php, holidayeditids.php, holidaycomm.php, holidaysupplierdateedit.php, holidayatolcert.php, holidayapiinfo.php, holidaycarhire.php, holidaychklist.php, holidaynotes.php, holidayreports.php, htfulledit.php, moneyinadd.php, moneyinview.php, moneyinfilehistory.php, moneyoutadd.php, moneyoutadddiscounts.php, moneyoutmp.php, moneyoutbsp.php, bsp.php, bsplist.php, refunds.php, suppliers.php, suppliersv.php, supplieradd.php, supplieredit.php, supplierview.php, diarylist.php, diarylistuser.php, diarylistcompleted.php, diaryadd.php, diaryedit.php, dailyreports.php, branchreports.php, groupreports.php, businesshouse.php, mailshot.php, groupmailshot.php, managementadmin.php, bespokequeries.php, printlog.php, mtdbranch.php, mtdgroup.php, companyadmin.php`.

**System Admin (Company Admin) reference editors:** `agency.php, user.php(+useradd/useredit), level.php(+leveladd/leveledit), userlog.php, moneyinanalysis.php, moneyoutanalysis.php, source.php, title.php, letter.php, airline.php, airport.php, bspcategory.php, carhireinsoffer.php, cartype.php, globaldefaults.php, holidaytype.php, transactionlog.php(+transactionloglist.php), letterhead.php, customeragencychange.php, country.php, crm.php, holidaytextmessages.php` (+ **Backup** `f19` — not exercised).

**Auth/session:** `index.php, checkexistingsession.php, logofflogin.php, refreshsession.php, logoff.php`.

**Identified but deliberately NOT executed (state‑changing/⚠):** `hsdelete.php, hadelete.php, htdelete.php, suppliercontactsdelete.php, diarydeletecompleted.php, logoff.php, logofflogin.php`, all report/document generators, `mailshot`/`groupmailshot` sends, `moneyout*`/`refunds` processing, `userlog.php` **Delete Log**, Company Admin **Backup**.

**POST‑only result pages:** `customerfound.php` (**captured** — see §5.1), `filehistory.php` (**captured** — returns a PDF), `enquiryfindsurname.php` (enquiry‑by‑surname results — structure inferred, not rendered). Customer create confirmed at `customeradd.php`.

---

## 12. Rebuild recommendations
1. **Model first.** Implement §6 as a relational schema (MySQL/Postgres) with real FKs, `agencyid` tenant scoping, and audit columns (created/updated by/at). Seed §7 lookups.
2. **Architecture.** A normal MVC web app (e.g. Laravel/Django/Rails/Node) with server routes replacing the `fNsubmit` POST‑router; RESTful resources for customers, holidays (+nested suppliers/flights/accommodation/travellers), suppliers, money‑in/out, bsp, enquiries, diary.
3. **AuthZ.** Replace `level.btn1..16` flags with a proper **role/permission** system; keep the concept of per‑feature toggles. Hash passwords (bcrypt/argon2). CSRF on all mutations; POST/PUT/DELETE semantics (no GET deletes). Optional: keep "single active session" as a configurable policy, but implement via session store, not URL force‑logoff.
4. **Documents.** Recreate the PDF templates (§8) from `globalsettings`/`letterhead` wording; keep the **print log** for compliance (ATOL).
5. **Reports.** Port the Daily/Branch/Group report catalogue (§9) as parameterised queries; support PDF + XLS/CSV. **Do not** port `bespokequeries.php` (raw SQL) — replace with safe saved reports.
6. **Integrations.** Recreate Sage/QuickBooks export formats (§10) — capture exact file layouts from the originals.
7. **Domain specifics to preserve.** ATOL/bonding protection flags & certificate; commission + VAT per supplier line; balance‑due‑weeks (`bdwks`) driving reminders; business‑house (credit account) statements; GDPR consent gating of mailshots; sports‑travel oriented holiday types/CRM categories; multi‑agency with AED currency.

## 13. Open items / recommended next step
This spec is complete for **UI, navigation, fields, workflows, reference data and the inferred model**, captured without altering the live system. To reach 100% fidelity on **exact column types, constraints, stored procedures, PDF layouts, report SQL and the Sage/QuickBooks file formats**, obtain from the current host:
- the **PHP source** (webroot), and
- a **`mysqldump --no-data`** (schema) plus a small sanitised sample.

Items previously marked *not rendered* are now largely captured (`customerfound.php`, `customeradd.php`, `filehistory.php` — see §5.1/§5.4). Since the vendor controls the host and will **not** provide source or a DB dump (confirmed), the rebuild proceeds **clean‑room** from this behavioural spec + the vendor user manual (§14) + authorised data exports (`docs/data-migration-plan.md`), targeting **functional equivalence** rather than byte‑for‑byte. The only remaining low‑footprint samples still worth collecting (they refine formatting, not the model): the enquiry‑by‑surname results (`enquiryfindsurname.php`), the refund workflow screens, one mailshot output file (XLS/TXT), and one sample of each key document/report **PDF** — all deliberately left untouched here to avoid print‑/transaction‑log writes.

---

## 14. Appendix A — Vendor user manual (v1.0, Sept 2014): confirmed behaviour

Cross‑checked against the official **WIZ Travel System User Manual** (29 pp., publicly linked from the footer). Confirmations and additions beyond the UI capture:

- **System is SaaS/concurrent‑licensed.** *"All information is stored remotely… You pay for use on the basis of the number of people using the system at the same time. There are a limited number of people who can use the system at any one time."* This confirms the single‑session/seat model and why logging off matters. (For our rebuild, seat‑limiting is optional.)
- **Session timeout, no auto‑logoff.** *"If you are logged on and not using the system for a period, the system will close your session, but this will not log you off automatically."* Matches `refreshsession.php` keep‑alive.
- **Explicit save model.** *"When you make a change or enter new information the system does not automatically update… press the add or update button on each page."* Confirms every sub‑form persists independently.
- **Three areas** — Front Office (customer‑facing bookings/receipts/file admin), Back Office (supplier payments, reports, marketing), System Admin (head‑office parameters, access‑restricted). Matches §4 grouping.
- **Customer search** — `%` wildcard (see §5.1); always search before creating to avoid duplicates.
- **Add‑holiday field guidance** — Duration = *nights* for foreign / *days* for UK; Holiday Type drives marketing/mailshot categorisation; Source tracks lead origin (website/recommendation/advertising); Order No is for Business Accounts.
- **Bonding logic (important domain rule).** Bonding = *how you (the agent) are financially protecting the booking*. If reselling a bonded supplier's package under ABTA, leave bonding = **ABTA**. If you package it under **your own ATOL**, choose **Package**, **Flight‑Plus**, or **Flight‑only** accordingly; on the ATOL certificate screen you then flag which elements/suppliers are ATOL‑protected. (Drives `bondingid` + the ATOL certificate in §5.3.)
- **"One line at a time" constraint.** Each supplier/flight/accommodation/traveller row must be added individually (press **Add** per line) — a UX quirk we can improve in the rebuild.
- **Confirmed/Ticketed default to No** and, until set to Yes, the booking appears on the *awaiting confirmation* / *awaiting ticket* lists in Daily Reports.
- **Traveller reuse ("Find Traveller Info").** For repeat travellers, the system finds people with the same surname and copies stored passport/API details into the new booking — with a reminder to re‑verify. Implies traveller/passenger details are reusable across bookings (consider a shared `person` record in the rebuild).
- **API info screen is read‑only** (view/copy‑paste to send suppliers) — matches §5.3.
- **Money In flow** — select supplier line, amount, payment type, analysis → **Add** (multiple lines allowed); generate **ATOL/Non‑ATOL receipt**; a panel shows outstanding per supplier.
- **Money Out flow** — see the expanded §5.5 (*Continue → Calculate → Remittance → Pay Now*); the discount button pays off file discounts the same way; a link opens commission amendment in a new tab.
- **BSP** — enter all fields down to (not including) Comm Value and Net Payable, click **Calculate** (fills those two), then **Submit**; used to reconcile IATA tickets.
- **Refunds** — manual states the refunds screen is *"to be updated"* (i.e. an evolving/partly‑built feature — verify current behaviour before porting).
- **Diary** — outstanding + completed task lists; add new task; view completed.
- **Management Admin** — amend receipts and supplier payments, and view a file's financial history (receipts edit → reprint receipt; supplier‑payments edit → delete record).
- **Transaction log (audit).** *"Data is automatically recorded for each receipt and supplier transaction… to prove exactly what was done and when."* Records **date/time, user, add/update/delete, type (Receipt/Payment), details** per file — a built‑in audit trail to replicate (§6.5).
- **Documents/letters** — the Documents screen generates letters/forms for customer or supplier; letterheads configurable (Standard / Logo / None + top margin) via `letterhead.php` and `globaldefaults.php`.
- **MTD / Sage setup (integration prerequisites).** Before MTD exports work: in **Agency Setup** add the Sage reference fields per agency; in **Suppliers** set each supplier's **Account Ref** and set **Travel Insurance Co = Yes** where applicable; then **Branch Reports → MTD Downloads** with a date range produces **Sage Receipts / Sage Payments** files. (Explains `accountref`, `travelinsurance`, and the agency Sage fields in §6.) Vendor notes only Sage was implemented first (QuickBooks buttons exist per capture).
- **Customer Agency Change** — a customer (even with bookings) can be reassigned to a different agency (§5, System Admin).

> **Net effect:** the manual corroborates the captured model and adds domain rules (bonding, awaiting‑lists, traveller reuse, audit log, MTD setup) — with **no contradictions**. Combined with data exports and sample documents (Track 2), this is sufficient for a faithful clean‑room rebuild without the vendor's source.

---

*Manual: "WIZ Travel System User Manual", Version 1.0, issued September 2014.*

---

*Captured read‑only on 2026‑08‑21 from `https://exdubaed.wiztravel.co.uk/`. No data on the WizTravel system was created, modified, deleted, emailed, paid or refunded during this capture.*

