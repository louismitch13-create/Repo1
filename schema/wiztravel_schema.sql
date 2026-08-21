-- =====================================================================
-- WizTravel clean-room rebuild — relational schema (DDL)
-- =====================================================================
-- Derived entirely from observed behaviour + the vendor user manual
-- (see docs/wiztravel-system-specification.md). Contains NO vendor code.
--
-- Target: MySQL 8 / MariaDB, InnoDB, utf8mb4.
-- Postgres notes: replace TINYINT(1)->BOOLEAN, AUTO_INCREMENT->GENERATED
--   ALWAYS AS IDENTITY, ENGINE/CHARSET lines removed, backticks->double quotes.
--
-- Conventions:
--   * snake_case, surrogate PK `id`.
--   * `legacy_id` on every migrated table = original WizTravel <entity>id,
--     so data migration (docs/data-migration-plan.md) is idempotent and
--     cross-references resolve.
--   * money = DECIMAL(12,2); flags = TINYINT(1); audit = created_at/updated_at.
--   * Currency is per-agency (WizTravel tenant uses AED).
-- =====================================================================

SET NAMES utf8mb4;
SET foreign_key_checks = 0;

-- ---------------------------------------------------------------------
-- 1. Reference / lookup tables
-- ---------------------------------------------------------------------
CREATE TABLE title (               -- legacy: title (titleid)
  id           INT AUTO_INCREMENT PRIMARY KEY,
  legacy_id    INT NULL UNIQUE,
  name         VARCHAR(30) NOT NULL              -- Mr, Mrs, Ms, Miss, Dr, Sir, Rt Hon, **, Mast, Mr & Mrs
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE source (              -- legacy: source (sourceid) — lead origin
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE holiday_type (        -- legacy: holidaytype (holidaytypeid) — sports-travel categories
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(80) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE country (             -- legacy: country (countryid) — ~249 ISO countries
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(80) NOT NULL,
  iso2 CHAR(2) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE crm_category (        -- legacy: crm (crmcategoryid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(80) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE airline (             -- legacy: airline
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  code VARCHAR(8) NULL, name VARCHAR(120) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE airport (             -- legacy: airport
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  code VARCHAR(8) NULL, name VARCHAR(160) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE bonding (             -- legacy: bonding (bondingid) — ATOL/ABTA/TTA schemes
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE bsp_category (        -- legacy: bspcategory (bspcategoryid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE purchase_type (       -- legacy: BSP purchasetypeid
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE refund_type (         -- legacy: refundtypeid (1=Supplier, 2=Customer = refund to/from party)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE car_type (            -- legacy: cartype (cartypeid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE car_hire_ins_offer (  -- legacy: carhireinsoffer (carhireinsofferid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(120) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE pay_in_type (         -- legacy: payintypeid (AMEX, BACS, Cash, Cheque, ...)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE payout_type (         -- legacy: payouttypeid (ACAS, Account, BACS, BSP, ...)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE vat_type (            -- legacy: vattypeid
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL,
  rate DECIMAL(5,2) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE money_in_analysis (   -- legacy: moneyinanalysis (moneyinanalysisid) — GL/analysis code
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(80) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE money_out_analysis (  -- legacy: moneyoutanalysis (moneyoutanalysisid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(80) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE letter_template (     -- legacy: letter — named letter/document templates
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  title VARCHAR(120) NOT NULL,
  recipient VARCHAR(40) NULL,      -- who it goes to (customer/supplier)
  body MEDIUMTEXT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE holiday_text_message (-- legacy: holidaytextmessages — SMS templates
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  title VARCHAR(120) NOT NULL,
  body TEXT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE letterhead (          -- legacy: letterhead (letterheadid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  title VARCHAR(120) NOT NULL,
  style ENUM('None','Standard','Logo-Banner','Logo-Left') NOT NULL DEFAULT 'Standard',
  top_margin INT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 2. Tenancy, users, permissions
-- ---------------------------------------------------------------------
CREATE TABLE agency (              -- legacy: agency (agencyid) — tenant/branch
  id            INT AUTO_INCREMENT PRIMARY KEY,
  legacy_id     INT NULL UNIQUE,
  name          VARCHAR(160) NOT NULL,
  trading_name  VARCHAR(160) NULL,               -- e.g. "ES Sport" (was mis-stored in address1 as "T/a Es Sport")
  currency_code CHAR(3) NOT NULL DEFAULT 'AED',   -- legacy: identifier
  phone VARCHAR(40) NULL, fax VARCHAR(40) NULL, email VARCHAR(160) NULL, website VARCHAR(160) NULL,
  address1      VARCHAR(120) NULL, address2 VARCHAR(120) NULL,
  town VARCHAR(80) NULL, county VARCHAR(80) NULL, postcode VARCHAR(20) NULL, country VARCHAR(80) NULL,
  vat_no        VARCHAR(40) NULL,                 -- vatno
  bonding_no    VARCHAR(60) NULL,                 -- bonding
  bonding_id    INT NULL,                         -- default bondingid
  atol_no       VARCHAR(40) NULL, atol_name VARCHAR(120) NULL,
  text_name     VARCHAR(40) NULL,                 -- SMS sender name (textname)
  caa_cert_email VARCHAR(160) NULL,
  receipt_footer TEXT NULL,                       -- receipt T&Cs footer
  -- Sage/MTD reference fields (manual §29 prerequisites):
  receipt_acc_ref VARCHAR(60) NULL, receipt_nominal_code VARCHAR(30) NULL, receipt_tax_code VARCHAR(20) NULL,
  payment_nominal_code VARCHAR(30) NULL, payment_tax_code VARCHAR(20) NULL, payment_ins_code VARCHAR(30) NULL,
  comm_account_ref VARCHAR(60) NULL, comm_sup_nominal VARCHAR(30) NULL, comm_ins_nominal VARCHAR(30) NULL,
  comm_mup_nominal VARCHAR(30) NULL,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE permission_level (    -- legacy: level (levelid) — Yes/No feature matrix (btn1..16,btn_r,btnholidayids)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  name VARCHAR(60) NOT NULL,       -- Roaming Admin, Local Admin, Local User, Roaming User, ...
  can_customers        TINYINT(1) NOT NULL DEFAULT 0,  -- btn1
  can_holidays         TINYINT(1) NOT NULL DEFAULT 0,  -- btn2
  can_suppliers_view   TINYINT(1) NOT NULL DEFAULT 0,  -- btn3
  can_supplier_payments TINYINT(1) NOT NULL DEFAULT 0, -- btn4
  can_mailshot         TINYINT(1) NOT NULL DEFAULT 0,  -- btn5
  can_bsp              TINYINT(1) NOT NULL DEFAULT 0,  -- btn6
  can_refunds          TINYINT(1) NOT NULL DEFAULT 0,  -- btn7
  can_daily_reports    TINYINT(1) NOT NULL DEFAULT 0,  -- btn8
  can_management_admin TINYINT(1) NOT NULL DEFAULT 0,  -- btn9
  can_business_house   TINYINT(1) NOT NULL DEFAULT 0,  -- btn10
  can_branch_reports   TINYINT(1) NOT NULL DEFAULT 0,  -- btn11
  can_company_admin    TINYINT(1) NOT NULL DEFAULT 0,  -- btn12
  can_suppliers_admin  TINYINT(1) NOT NULL DEFAULT 0,  -- btn13
  can_group_reports    TINYINT(1) NOT NULL DEFAULT 0,  -- btn14
  can_diary            TINYINT(1) NOT NULL DEFAULT 0,  -- btn15
  can_group_mailshot   TINYINT(1) NOT NULL DEFAULT 0,  -- btn16
  can_reports_extra    TINYINT(1) NOT NULL DEFAULT 0,  -- btn_r
  can_reassign_holiday_ids TINYINT(1) NOT NULL DEFAULT 0 -- btnholidayids
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE app_user (            -- legacy: user (userid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  username     VARCHAR(30) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,          -- REBUILD: bcrypt/argon2 (legacy stored plaintext)
  title_id     INT NULL,
  firstname    VARCHAR(60) NULL, surname VARCHAR(60) NULL,
  initials     VARCHAR(10) NULL,                -- used in logs/stamps
  letter_name  VARCHAR(120) NULL,               -- signature name printed on letters
  level_id     INT NULL,
  agency_id    INT NULL,
  is_active    TINYINT(1) NOT NULL DEFAULT 1,
  last_login_at DATETIME NULL,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_user_title  FOREIGN KEY (title_id) REFERENCES title(id),
  CONSTRAINT fk_user_level  FOREIGN KEY (level_id) REFERENCES permission_level(id),
  CONSTRAINT fk_user_agency FOREIGN KEY (agency_id) REFERENCES agency(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE global_settings (     -- legacy: globalsettings (globalsettingsid=1) — one row (or per agency)
  id INT AUTO_INCREMENT PRIMARY KEY,
  agency_id INT NULL,
  vat_rate DECIMAL(5,2) NULL,
  balance_due_weeks_default INT NULL,           -- bdwksdefault
  report_conf_due_days INT NULL,                -- rptconfduedays
  report_tickets_due_days INT NULL,             -- rptticketsduedays
  receipt_wording_atol TEXT NULL,
  receipt_wording_abta TEXT NULL,
  invoice_wording_atol TEXT NULL,
  CONSTRAINT fk_gs_agency FOREIGN KEY (agency_id) REFERENCES agency(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 3. Suppliers
-- ---------------------------------------------------------------------
CREATE TABLE supplier (            -- legacy: supplier (supplierid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  agency_id INT NULL,
  name VARCHAR(160) NOT NULL,
  phone VARCHAR(40) NULL, fax VARCHAR(40) NULL,
  email VARCHAR(160) NULL, website VARCHAR(160) NULL,
  address1 VARCHAR(120) NULL, address2 VARCHAR(120) NULL,
  town VARCHAR(80) NULL, county VARCHAR(80) NULL, postcode VARCHAR(20) NULL,
  country VARCHAR(80) NULL,
  bonding_no VARCHAR(60) NULL,
  commission_rate DECIMAL(5,2) NULL,            -- commrate
  payout_type_id INT NULL,
  agency_agreement TINYINT(1) NOT NULL DEFAULT 0,
  vat_type_id INT NULL,
  account_ref VARCHAR(60) NULL,                 -- accountref (Sage/MTD)
  travel_insurance TINYINT(1) NOT NULL DEFAULT 0,
  notes TEXT NULL,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_sup_agency FOREIGN KEY (agency_id) REFERENCES agency(id),
  CONSTRAINT fk_sup_payout FOREIGN KEY (payout_type_id) REFERENCES payout_type(id),
  CONSTRAINT fk_sup_vat    FOREIGN KEY (vat_type_id) REFERENCES vat_type(id),
  INDEX ix_sup_name (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE supplier_contact (    -- legacy: suppliercontacts (suppliercontactsid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  supplier_id INT NOT NULL,
  name VARCHAR(120) NULL, position VARCHAR(120) NULL,
  phone VARCHAR(40) NULL, email VARCHAR(160) NULL, fax VARCHAR(40) NULL,
  CONSTRAINT fk_supcontact_sup FOREIGN KEY (supplier_id) REFERENCES supplier(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 4. Customers, consent, CRM, enquiries
-- ---------------------------------------------------------------------
CREATE TABLE customer (            -- legacy: customer (customerid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  agency_id INT NULL,
  title_id INT NULL,
  firstname VARCHAR(60) NULL, middlename VARCHAR(60) NULL, surname VARCHAR(60) NULL,
  company_name VARCHAR(160) NULL,
  address1 VARCHAR(120) NULL, address2 VARCHAR(120) NULL,
  town VARCHAR(80) NULL, county VARCHAR(80) NULL, postcode VARCHAR(20) NULL,
  home_phone VARCHAR(40) NULL, mobile_phone VARCHAR(40) NULL, work_phone VARCHAR(40) NULL,
  email VARCHAR(160) NULL,
  mail_post TINYINT(1) NOT NULL DEFAULT 0,      -- mailpost opt-in
  mail_email TINYINT(1) NOT NULL DEFAULT 0,     -- maile opt-in
  mail_text TINYINT(1) NOT NULL DEFAULT 0,      -- mailtxt opt-in
  letter_start VARCHAR(120) NULL,               -- letterstart (salutation)
  profile TEXT NULL,                            -- frequent-flyer/dietary/etc.
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_cust_agency FOREIGN KEY (agency_id) REFERENCES agency(id),
  CONSTRAINT fk_cust_title  FOREIGN KEY (title_id) REFERENCES title(id),
  INDEX ix_cust_surname (surname), INDEX ix_cust_postcode (postcode)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE customer_dp (         -- legacy: customerdp — GDPR/data-protection consent
  id INT AUTO_INCREMENT PRIMARY KEY,
  customer_id INT NOT NULL,
  marketing_consent TINYINT(1) NOT NULL DEFAULT 0,     -- dpmarketing
  marketing_method ENUM('None','Email','Letter','Phone','Text','Verbal') NULL, -- dpmethodm
  marketing_date DATE NULL,
  statistical_consent TINYINT(1) NOT NULL DEFAULT 0,   -- dpstatistical
  statistical_method ENUM('None','Email','Letter','Phone','Text','Verbal') NULL,-- dpmethods
  statistical_date DATE NULL,
  CONSTRAINT fk_dp_cust FOREIGN KEY (customer_id) REFERENCES customer(id) ON DELETE CASCADE,
  UNIQUE KEY uq_dp_customer (customer_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE customer_crm (        -- legacy: customercrm (M:N customer <-> crm_category)
  customer_id INT NOT NULL,
  crm_category_id INT NOT NULL,
  PRIMARY KEY (customer_id, crm_category_id),
  CONSTRAINT fk_ccrm_cust FOREIGN KEY (customer_id) REFERENCES customer(id) ON DELETE CASCADE,
  CONSTRAINT fk_ccrm_cat  FOREIGN KEY (crm_category_id) REFERENCES crm_category(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE enquiry (             -- legacy: enquiry (enquiryid / "Enquiry No")
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  customer_id INT NOT NULL,
  user_id INT NULL,
  enquiry_date DATE NULL,
  traveller_names TEXT NULL,
  adults INT NULL, children INT NULL, infants INT NULL,
  travel_date DATE NULL, duration VARCHAR(40) NULL,
  details_customer TEXT NULL, details_agent TEXT NULL,
  holiday_cost DECIMAL(12,2) NULL, destination VARCHAR(120) NULL,
  converted TINYINT(1) NOT NULL DEFAULT 0,      -- "Conv." — converted to booking
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_enq_cust FOREIGN KEY (customer_id) REFERENCES customer(id),
  CONSTRAINT fk_enq_user FOREIGN KEY (user_id) REFERENCES app_user(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 5. Holidays (bookings / "File") and child collections
-- ---------------------------------------------------------------------
CREATE TABLE holiday (             -- legacy: holiday (holidayid == holidayno == "File No")
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  file_no INT NULL UNIQUE,                       -- customer-visible File No (== legacy holidayno)
  customer_id INT NOT NULL,
  user_id INT NULL,                              -- owning consultant
  agency_id INT NULL,
  holiday_type_id INT NULL,
  source_id INT NULL,
  country_id INT NULL,
  bonding_id INT NULL,                           -- how the agent bonds the booking (ABTA/ATOL/...)
  date_booked DATE NULL,
  departure_date DATE NULL,
  duration VARCHAR(40) NULL,                     -- nights (foreign) / days (UK)
  pax_num INT NULL,
  destination VARCHAR(120) NULL,
  order_no VARCHAR(60) NULL,                     -- business-account PO
  welcome_home TINYINT(1) NOT NULL DEFAULT 0,
  balance_due_weeks INT NULL,                    -- bdwks
  business_house TINYINT(1) NOT NULL DEFAULT 0,  -- bizhse (credit-account booking)
  cancelled TINYINT NOT NULL DEFAULT 0,          -- cancelledholiday: 0=No, 1=Yes-Autobalance, 2=Yes-Query
  other_details TEXT NULL,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_hol_cust  FOREIGN KEY (customer_id) REFERENCES customer(id),
  CONSTRAINT fk_hol_user  FOREIGN KEY (user_id) REFERENCES app_user(id),
  CONSTRAINT fk_hol_agency FOREIGN KEY (agency_id) REFERENCES agency(id),
  CONSTRAINT fk_hol_type  FOREIGN KEY (holiday_type_id) REFERENCES holiday_type(id),
  CONSTRAINT fk_hol_source FOREIGN KEY (source_id) REFERENCES source(id),
  CONSTRAINT fk_hol_country FOREIGN KEY (country_id) REFERENCES country(id),
  CONSTRAINT fk_hol_bonding FOREIGN KEY (bonding_id) REFERENCES bonding(id),
  INDEX ix_hol_departure (departure_date)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE holiday_supplier (    -- legacy: holidaysupplier (holidaysupplierid) — a cost line
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NOT NULL,
  supplier_id INT NULL,
  booking_ref VARCHAR(80) NULL,
  cost DECIMAL(12,2) NULL,
  confirmed TINYINT(1) NOT NULL DEFAULT 0,       -- defaults No -> awaiting-confirmation list
  ticketed  TINYINT(1) NOT NULL DEFAULT 0,       -- defaults No -> awaiting-ticket list
  entry_date DATE NULL,                          -- holidaysupplierdateedit
  atol_protected TINYINT(1) NOT NULL DEFAULT 0,  -- ATOL certificate flag
  commission_rate DECIMAL(5,2) NULL,             -- hscommrate
  commission_value DECIMAL(12,2) NULL,           -- commvalue
  vat_rate DECIMAL(5,2) NULL,                    -- hsvatrate
  vat_value DECIMAL(12,2) NULL,                  -- hsvatvalue
  CONSTRAINT fk_hs_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id) ON DELETE CASCADE,
  CONSTRAINT fk_hs_sup FOREIGN KEY (supplier_id) REFERENCES supplier(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE holiday_flight (      -- legacy: holiday flights
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NOT NULL,
  from_airport VARCHAR(80) NULL, to_airport VARCHAR(80) NULL,
  airline VARCHAR(80) NULL, flight_no VARCHAR(20) NULL,
  flight_date DATE NULL,
  departure_time VARCHAR(10) NULL, arrival_time VARCHAR(10) NULL, checkin_time VARCHAR(10) NULL,
  class VARCHAR(20) NULL, baggage VARCHAR(40) NULL, seats VARCHAR(40) NULL,
  lnd VARCHAR(20) NULL,                          -- "LND" (landing/booking ref field)
  print_order INT NULL,
  CONSTRAINT fk_hf_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE holiday_accommodation(-- legacy: holidayaccommodation (holidayaccomodationid)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NOT NULL,
  supplier_id INT NULL,                          -- holidaysupplieridacc link
  destination VARCHAR(120) NULL,                 -- accdestination
  name VARCHAR(160) NULL,                        -- accname
  start_date DATE NULL,                          -- accdate
  nights INT NULL,                               -- accnights
  room VARCHAR(80) NULL,                         -- accroom
  print_order INT NULL,                          -- accprintorder
  CONSTRAINT fk_ha_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id) ON DELETE CASCADE,
  CONSTRAINT fk_ha_sup FOREIGN KEY (supplier_id) REFERENCES supplier(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Reusable person/traveller identity (manual: "Find Traveller Info" reuses stored details)
CREATE TABLE person (              -- optional consolidation of repeat travellers
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL,
  title_id INT NULL,
  firstname VARCHAR(60) NULL, middlename VARCHAR(60) NULL, surname VARCHAR(60) NULL,
  date_of_birth DATE NULL,
  passport_no VARCHAR(40) NULL, place_of_issue VARCHAR(80) NULL,
  issue_date DATE NULL, expiry_date DATE NULL,
  nationality VARCHAR(60) NULL, place_of_birth VARCHAR(80) NULL, occupation VARCHAR(80) NULL,
  emergency_contact VARCHAR(120) NULL, emergency_relationship VARCHAR(60) NULL, emergency_phone VARCHAR(40) NULL,
  ins_company VARCHAR(120) NULL, ins_policy_no VARCHAR(60) NULL,
  ins_emergency_contact VARCHAR(120) NULL, ins_emergency_phone VARCHAR(40) NULL,
  require_oxygen TINYINT(1) NOT NULL DEFAULT 0, require_dialysis TINYINT(1) NOT NULL DEFAULT 0,
  require_electrical_medical TINYINT(1) NOT NULL DEFAULT 0, require_sharps TINYINT(1) NOT NULL DEFAULT 0,
  require_wheelchair TINYINT(1) NOT NULL DEFAULT 0,
  notes TEXT NULL,
  CONSTRAINT fk_person_title FOREIGN KEY (title_id) REFERENCES title(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE holiday_traveller (   -- legacy: holidaytravellers (holidaytravellersid) + htfulledit fields
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NOT NULL,
  person_id INT NULL,                            -- optional link to reusable person
  title_id INT NULL,
  firstname VARCHAR(60) NULL, middlename VARCHAR(60) NULL, surname VARCHAR(60) NULL,
  date_of_birth DATE NULL,
  -- full/API record (htfulledit.php):
  passport_no VARCHAR(40) NULL, place_of_issue VARCHAR(80) NULL,
  issue_date DATE NULL, expiry_date DATE NULL,
  nationality VARCHAR(60) NULL, place_of_birth VARCHAR(80) NULL, occupation VARCHAR(80) NULL,
  emergency_contact VARCHAR(120) NULL, emergency_relationship VARCHAR(60) NULL, emergency_phone VARCHAR(40) NULL,
  ins_company VARCHAR(120) NULL, ins_policy_no VARCHAR(60) NULL,
  ins_emergency_contact VARCHAR(120) NULL, ins_emergency_phone VARCHAR(40) NULL,
  require_oxygen TINYINT(1) NOT NULL DEFAULT 0, require_dialysis TINYINT(1) NOT NULL DEFAULT 0,
  require_electrical_medical TINYINT(1) NOT NULL DEFAULT 0, require_sharps TINYINT(1) NOT NULL DEFAULT 0,
  require_wheelchair TINYINT(1) NOT NULL DEFAULT 0,
  notes TEXT NULL,
  CONSTRAINT fk_ht_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id) ON DELETE CASCADE,
  CONSTRAINT fk_ht_person FOREIGN KEY (person_id) REFERENCES person(id),
  CONSTRAINT fk_ht_title FOREIGN KEY (title_id) REFERENCES title(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE holiday_car_hire (    -- legacy: holidaycarhire
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NOT NULL,
  pickup_date DATE NULL, pickup_time VARCHAR(10) NULL, pickup_point VARCHAR(120) NULL,
  dropoff_date DATE NULL, dropoff_time VARCHAR(10) NULL, dropoff_point VARCHAR(120) NULL,
  car_type_id INT NULL, doors INT NULL, seats INT NULL,
  automatic TINYINT(1) NOT NULL DEFAULT 0, aircon TINYINT(1) NOT NULL DEFAULT 0,
  convertible TINYINT(1) NOT NULL DEFAULT 0,
  car_hire_ins_offer_id INT NULL,
  notes TEXT NULL,
  CONSTRAINT fk_hch_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id) ON DELETE CASCADE,
  CONSTRAINT fk_hch_ct FOREIGN KEY (car_type_id) REFERENCES car_type(id),
  CONSTRAINT fk_hch_io FOREIGN KEY (car_hire_ins_offer_id) REFERENCES car_hire_ins_offer(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE holiday_checklist (   -- legacy: holidaychklist (1:1)
  id INT AUTO_INCREMENT PRIMARY KEY,
  holiday_id INT NOT NULL,
  chk_insurance TINYINT(1) NOT NULL DEFAULT 0,          -- chkins
  chk_passport_british_citizen TINYINT(1) NOT NULL DEFAULT 0, -- chkpassbc
  chk_passport_british_subject TINYINT(1) NOT NULL DEFAULT 0, -- chkpassbs
  chk_passport_other TINYINT(1) NOT NULL DEFAULT 0,    -- chkpassother
  chk_visa TINYINT(1) NOT NULL DEFAULT 0,              -- chkvisa
  chk_tickets_collected TINYINT(1) NOT NULL DEFAULT 0, -- chkticketscollected
  docs_signed TINYINT(1) NOT NULL DEFAULT 0,           -- docssigned
  api_submitted TINYINT(1) NOT NULL DEFAULT 0,         -- apisubmitted
  seats_prebooked TINYINT(1) NOT NULL DEFAULT 0,       -- seatesprebooked
  CONSTRAINT fk_hck_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id) ON DELETE CASCADE,
  UNIQUE KEY uq_checklist_hol (holiday_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE holiday_note (        -- legacy: holidaynotes (append-only)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NOT NULL,
  user_id INT NULL,
  note TEXT NOT NULL,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_hn_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id) ON DELETE CASCADE,
  CONSTRAINT fk_hn_user FOREIGN KEY (user_id) REFERENCES app_user(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 6. Financials
-- ---------------------------------------------------------------------
CREATE TABLE money_in (            -- legacy: moneyin (moneyinid) — customer receipts
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NOT NULL,
  supplier_id INT NULL,                          -- which cost line the receipt is against
  receipt_date DATE NULL,
  pay_ref VARCHAR(80) NULL,
  amount DECIMAL(12,2) NOT NULL,
  pay_in_type_id INT NULL,
  analysis_id INT NULL,                          -- money_in_analysis
  user_id INT NULL,
  atol TINYINT(1) NOT NULL DEFAULT 0,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_mi_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id),
  CONSTRAINT fk_mi_sup FOREIGN KEY (supplier_id) REFERENCES supplier(id),
  CONSTRAINT fk_mi_pit FOREIGN KEY (pay_in_type_id) REFERENCES pay_in_type(id),
  CONSTRAINT fk_mi_an  FOREIGN KEY (analysis_id) REFERENCES money_in_analysis(id),
  CONSTRAINT fk_mi_user FOREIGN KEY (user_id) REFERENCES app_user(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE money_out (           -- legacy: moneyout (moneyoutid) — supplier payments
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NULL,
  supplier_id INT NULL,
  payment_date DATE NULL,                         -- moneyoutdate
  cheque_no VARCHAR(40) NULL,
  gross DECIMAL(12,2) NULL,
  commission DECIMAL(12,2) NULL,
  vat DECIMAL(12,2) NULL,
  net DECIMAL(12,2) NULL,
  vat_type_id INT NULL,
  payout_type_id INT NULL,
  analysis_id INT NULL,                           -- money_out_analysis
  is_discount TINYINT(1) NOT NULL DEFAULT 0,      -- moneyoutadddiscounts flow
  user_id INT NULL,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_mo_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id),
  CONSTRAINT fk_mo_sup FOREIGN KEY (supplier_id) REFERENCES supplier(id),
  CONSTRAINT fk_mo_vt  FOREIGN KEY (vat_type_id) REFERENCES vat_type(id),
  CONSTRAINT fk_mo_pot FOREIGN KEY (payout_type_id) REFERENCES payout_type(id),
  CONSTRAINT fk_mo_an  FOREIGN KEY (analysis_id) REFERENCES money_out_analysis(id),
  CONSTRAINT fk_mo_user FOREIGN KEY (user_id) REFERENCES app_user(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE bsp (                 -- legacy: bsp (bspid) — IATA billing settlement plan
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NULL,
  bsp_date DATE NULL,
  purchase_type_id INT NULL,
  bsp_category_id INT NULL,
  commission_rate DECIMAL(5,2) NULL,             -- bspcommrate
  gross_amount DECIMAL(12,2) NULL,
  ticket_no VARCHAR(40) NULL,
  tax DECIMAL(12,2) NULL,                        -- bsptax
  airline VARCHAR(80) NULL,
  commission_value DECIMAL(12,2) NULL,           -- bspcommvalue
  net_payable DECIMAL(12,2) NULL,
  paid TINYINT(1) NOT NULL DEFAULT 0,            -- via moneyoutbsp pay run
  CONSTRAINT fk_bsp_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id),
  CONSTRAINT fk_bsp_pt  FOREIGN KEY (purchase_type_id) REFERENCES purchase_type(id),
  CONSTRAINT fk_bsp_cat FOREIGN KEY (bsp_category_id) REFERENCES bsp_category(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE refund (              -- legacy: refunds (workflow "to be updated" per manual — verify)
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  holiday_id INT NULL,
  refund_type_id INT NULL,
  amount DECIMAL(12,2) NULL,
  status VARCHAR(40) NULL,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_ref_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id),
  CONSTRAINT fk_ref_rt  FOREIGN KEY (refund_type_id) REFERENCES refund_type(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 7. Operational / audit
-- ---------------------------------------------------------------------
CREATE TABLE diary (               -- legacy: diary (diaryid) — tasks
  id INT AUTO_INCREMENT PRIMARY KEY, legacy_id INT NULL UNIQUE,
  diary_date DATE NULL,
  user_id INT NULL,
  holiday_id INT NULL,
  complete TINYINT(1) NOT NULL DEFAULT 0,
  entry TEXT NULL,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_diary_user FOREIGN KEY (user_id) REFERENCES app_user(id),
  CONSTRAINT fk_diary_hol  FOREIGN KEY (holiday_id) REFERENCES holiday(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE print_log (           -- legacy: printlog — document print audit
  id INT AUTO_INCREMENT PRIMARY KEY,
  holiday_id INT NULL,
  report_name VARCHAR(120) NULL,
  printed_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  user_id INT NULL,
  CONSTRAINT fk_pl_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id),
  CONSTRAINT fk_pl_user FOREIGN KEY (user_id) REFERENCES app_user(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE transaction_log (     -- legacy: transactionlog — auto audit of receipts/payments
  id INT AUTO_INCREMENT PRIMARY KEY,
  holiday_id INT NULL,
  occurred_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  user_id INT NULL,
  action ENUM('add','update','delete') NULL,
  txn_type ENUM('Receipt','Payment') NULL,
  details TEXT NULL,
  CONSTRAINT fk_tl_hol FOREIGN KEY (holiday_id) REFERENCES holiday(id),
  CONSTRAINT fk_tl_user FOREIGN KEY (user_id) REFERENCES app_user(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

SET foreign_key_checks = 1;
-- End of schema.
