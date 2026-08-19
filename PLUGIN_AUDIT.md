# PLUGIN_AUDIT.md — Reverse-Engineering Report

**Subject site:** `https://www.es-sport.ae` (es-sport.ae — WooCommerce, sports-hospitality / ticket + hotel reseller)
**Plugins audited:**
1. **Abu Dhabi Grand Prix** — dir `adgp/`, v1.0.6, author "ES Sports", **active**
2. **ES Sports Booking** — dir `es-booking/`, v1.0.16, author "Muditha Maduranga", **active** (internal/marketing name in code: *"Rezlive Hotel Booking"*)

**Audit date:** 2026-08-19 · **Mode:** read-only, no files modified.
**Live environment:** WordPress 7.0.4 · PHP 8.5.9 · MySQL 8.0.46 · WooCommerce 10.9.4 · active theme `expatsport` ("Expat Sport 2024" v1.0).

---

## 0. Method, evidence base, and an important limitation

This repository (`Repo1`) contains only a placeholder `README.md`; **the plugin source is not in the repo.** The audit was therefore performed against the *live* installation through two channels:

- **The site's WordPress MCP connector** (`royal-mcp`, api-key auth) — used read-only to list plugins, options, cron, post types, and REST namespaces.
- **Direct HTTP retrieval** of publicly served plugin assets.

**Critical access note (also a finding — see §8):** the `/wp-content/plugins/` tree has **directory auto-indexing enabled**, so the entire file tree of both plugins is publicly browsable, and every static asset (CSS, JS — including *un-minified* source `src/booking.js`, `readme.txt`, `composer.lock`, `package.json`) is directly downloadable without authentication.

**Limitation on PHP internals:** `.php` files execute server-side and return `200` with an empty body (they are guarded by `if (!defined('ABSPATH'))`). I can enumerate their **paths** (via the 200-vs-404 existence oracle and the auto-index), but I **cannot read PHP source**. Therefore every claim about server-side PHP behaviour below is **inferred** from: (a) the client-side JS request/response contracts, (b) the plugin's stored options, (c) `readme.txt`, (d) the file tree, and (e) the live WP registries (post types, cron, REST). Where a statement is inferred rather than directly observed, it is marked **(inferred)**. Claims backed by a downloadable file cite `path:line`.

**No obfuscation / no ionCube / no base64-packed payloads** were found in any readable file. Production JS is either standard minified (`assets/js/booking.js`) or shipped as readable source (`src/booking.js`).

---

## 1. Executive summary (read this first)

- **The two plugins are functionally coupled through the theme.** `adgp` renders the F1 ticket catalogue and "Buy" buttons; for ticket variants sold *with hotel*, it hands off to `es-booking`'s hotel-search widget, glued together by `expatsport` theme JavaScript (`f1*` functions and custom DOM events). Neither plugin `require()`s the other, but neither delivers the end-to-end "ticket + 2-night hotel" flow alone.
- **`es-booking` is the only component with a live external inventory integration, and it is Rezlive (hotels), not tickets.** It calls the **Rezlive XML API** for hotel search, hotel details, pre-book (price lock), booking, cancellation, and cancellation-policy retrieval.
- **The ticket feeds you flagged — XS2Event, Platinumlist, or any third-party ticket-inventory API — do not appear anywhere.** F1 tickets are entered **manually** as a custom "ticket" post type with per-ticket price/availability/amenities and a link to a WooCommerce product. This is a load-bearing conclusion for the rebuild decision.
- **`es-booking` silently vendors an entire commercial plugin** — *Stachethemes Seat Planner* — inside `es-booking/seat-planner/` (~50,000 files including its own `node_modules`). That sub-plugin, not the Rezlive code, is what actually owns the WooCommerce seat/auditorium product type, order lifecycle, QR tickets, custom emails, cart timer, and checkout validation.
- **Multiple serious hygiene/security issues:** public source exposure, **plaintext Rezlive credentials** stored as autoloaded options, a production site pointed at the **Rezlive *simulator* endpoint over plaintext HTTP**, `node_modules`/`composer.phar`/`debug-pdf.html` shipped to production, a **duplicate** "ES Sports Booking" install, and version drift. Details in §8.

---

## 2. Plugin A — Abu Dhabi Grand Prix (`adgp/`)

### 2.1 PURPOSE
`adgp` is a **self-contained F1 ticket merchandiser and landing-page renderer for the Abu Dhabi Grand Prix**. It stores editorial content (race information, weekend programme, notices) and a catalogue of *ticket* entries (grandstand/suite/hospitality categories with price, availability, amenities, and an optional "includes hotel" flag), then renders a filterable ticket list on the F1 experience page. Clicking "Buy" either (a) adds the mapped WooCommerce product to the cart via AJAX, or (b) for hotel-bundled tickets, redirects to the package product page (handled by `es-booking` + theme) carrying the chosen quantity and grandstand anchor. It performs **no external API calls** and manages inventory manually.

### 2.2 ENTRY POINTS
- **Main file (inferred):** `adgp/adgp.php` (the directory root is masked by an `index.php`; the plugin registers under slug `adgp`, name "Abu Dhabi Grand Prix"). Directly readable code confirms the enqueue handles `adgp-frontend-css`, `adgp-app`, and localized objects `adgpData`, `adgpHotelLanding`, `adgpTicketAdmin`, `adgpAdmin`.
- **Sub-directories:** `assets/` (css, js, `fcar.svg`), `includes/` (PHP, index-guarded), `templates/` (PHP, index-guarded).
- **Activation/deactivation hooks:** not directly observable (PHP unreadable). No `adgp_*` cron event exists in the live scheduler, so it registers **no cron** (see §2.4). **(inferred: activation likely only registers the ticket CPT + default `adgp_settings`.)**
- **Load order:** front-end assets load on the F1 experience page and on WooCommerce product pages (`hotel-landing.js` is present on `/product/…`), i.e. conditionally by template.

### 2.3 EXTERNAL API INTEGRATIONS
**None.** No `wp_remote_*`, `fetch()` to third parties, or external URLs appear in any readable asset. The only `fetch()` in `assets/js/frontend.js:438` targets the site's own `admin-ajax.php` (`adgpData.ajaxUrl`). **There is no XS2Event, Platinumlist, or ticket-inventory feed.**

### 2.4 WORDPRESS FOOTPRINT
- **Custom post type:** a private **"ticket"** type (**inferred** — not REST-exposed and not returned by the public type list, but proven by the ticket-editor meta boxes in `assets/js/admin-ticket.js`: an image **gallery** field writing `.adgp-gallery-ids` and an **amenities repeater** posting `adgp_amenities[i][icon]` / `adgp_amenities[i][label]`, `admin-ticket.js:83-107`). Tickets are serialized server-side into `adgpData.tickets` for the front end.
- **Taxonomies:** none evident.
- **Custom DB tables:** none evident (no dbDelta signals; content lives in options + post meta).
- **Options:** a **single** option **`adgp_settings`** (autoloaded) holding all editorial content and config. Live value observed via MCP includes: `section_title`, `notice_text`, `intro_text`, `race_information` (HTML), `programme` (HTML), `currency_label` = `AED`, `vat_label_enabled` = `1`, `vat_label_text` = "(All taxes & charges included)", `show_map` = `1`, `redirect_after_add` = `cart`, `side_image_1_id/_link/_alt`, `side_image_2_*`. **Note:** `side_image_1_link` leaks a staging host: `https://stg-26.es-sport.ae/wp-content/uploads/2026/07/f1-official-reseller-1-scaled.png`.
- **Post meta (inferred, per ticket):** gallery attachment IDs, amenities array, price / original price, availability flag, sold-out flag, max-per-order, qty-available, mapped WooCommerce product ID, and for hotel tickets: `hotelProductUrl`, `hotelQtyEnabled`, `hotelSectionId` (derived from the ticket schema consumed in `frontend.js`).
- **Shortcode / render target:** renders the app container `#adgpApp` with `#ticketList`, `#adgpMessage`, and a decorative `#adgpRaceCar` (all present in the live F1 page HTML). **(inferred: exposed via a `[adgp_*]` shortcode or theme template tag.)**
- **REST routes:** none (confirmed — no `adgp` namespace in `/wp-json/`).
- **Cron:** none (confirmed — no `adgp_*` hook in the live cron dump).
- **AJAX handlers:** `wp_ajax_adgp_add_to_cart` / `wp_ajax_nopriv_adgp_add_to_cart` (**inferred** from `frontend.js:433` `action = 'adgp_add_to_cart'`; nonce field `adgpData.nonce`). Request: `ticket_id`, `quantity`, `nonce`. Response: `{success, data:{message, redirect}}` (`frontend.js:446-467`).

### 2.5 WOOCOMMERCE COUPLING — **MODERATE**
- The Buy action maps a ticket to a WooCommerce **product** and adds it to the cart server-side, then honors `redirect_after_add=cart` (`frontend.js:406-479`; `adgp_settings.redirect_after_add`).
- Ticket schema exposes price/original-price/VAT-label directly, i.e. `adgp` **displays** Woo pricing but there is **no evidence** it modifies checkout, orders, coupons, or Woo emails.
- Hotel-bundled tickets do **not** add to cart; they redirect to the package product URL with `adgp_qty`/`adgp_section` query args (`frontend.js:373-394`), deferring cart/checkout to `es-booking` + theme.
- Verdict: **moderate** — it creates cart lines and reads product pricing, but does not touch the order lifecycle.

### 2.6 THIRD-PARTY SIDE EFFECTS
None. No emails, no CRM/Zoho push, no webhooks, no file writes, no external notifications in readable code.

### 2.7 FRONT-END SURFACE
- **Assets:** `assets/css/frontend.css` (~51 KB — a large bespoke stylesheet, so a substantial visual surface), `assets/css/admin.css`, `assets/js/frontend.js` (~42 KB, the ticket-list SPA: filtering by grandstand/session/category, qty steppers, amenities, map-section highlight), `assets/js/hotel-landing.js` (product-page glue), `assets/js/admin-settings.js` (settings image uploaders), `assets/js/admin-ticket.js` (ticket gallery + amenities meta boxes), `assets/fcar.svg` (decorative race-car).
- **Ticket data model** (consumed in `frontend.js`): `id, name, group, description, raceInformation, programme, price, priceFinal, priceOriginal, hidePrice, soldOut, availability ('coming_soon'|…), qtyAvailable, maxPerOrder, withHotel, hotelProductUrl, hotelQtyEnabled, hotelSectionId, amenities[{label,url}]`, plus filter facets grandstand/session/category. Grandstand→map-section names are hardcoded in `frontend.js:35-57` (e.g. "Main Grandstand", "Shams Suite", "Abu Dhabi Hill (General Admission)").
- **Pages likely dependent:** the F1 experience page `/sports-experience/f1-abu-dhabi-grand-prix/` (confirmed to load `adgp/assets/css/frontend.css` and render `#adgpApp`), and any WooCommerce product page reached via a hotel-ticket redirect (loads `hotel-landing.js`).

### 2.8 CODE QUALITY & RISK (adgp)
- Client code is clean, framework-free ES5-ish, with escaping helpers (`escapeHtml`, `escapeAttr`). Ticket **`description/raceInformation/programme` are injected as raw HTML** (`frontend.js:129-152`) — acceptable only because the source is trusted admin content; still an XSS vector if a lower-privileged role can edit tickets.
- Staging URL persisted in production option (`adgp_settings.side_image_1_link` → `stg-26.es-sport.ae`).
- No nonces observable on the settings/ticket admin POST (PHP unreadable — flag for manual review).
- No deprecated-API or PHP-version smells detectable without source.

---

## 3. Plugin B — ES Sports Booking / "Rezlive Hotel Booking" (`es-booking/`)

### 3.1 PURPOSE
`es-booking` is a **Rezlive-backed hotel-reservation engine bolted onto WooCommerce**, plus a **vendored commercial seat-booking plugin**. Its own code provides a multi-step hotel search → room select → guest details → **pre-book price-lock** → add-to-cart flow driven entirely by AJAX against the Rezlive XML API, generates a branded **PDF hotel voucher** (via bundled dompdf), and provides an admin **booking history** panel that can fetch booking details, retrieve cancellation policy, and **cancel/refund** bookings through Rezlive. Bundled inside it, `seat-planner/` is *Stachethemes Seat Planner*, which supplies a seat-map/auditorium WooCommerce product type and owns the seat order lifecycle (QR tickets, custom emails, cart timer, checkout validation). On es-sport.ae the hotel engine is the "Accommodation" step of the F1 package purchase.

### 3.2 ENTRY POINTS
- **Main file:** `es-booking/rezlive-hotel-booking.php` (confirmed present via existence oracle; `readme.txt` header "Rezlive Hotel Booking", `Stable tag: 1.0.15`, `Requires PHP: 7.4`).
- **`uninstall.php`** present (confirmed) — runs cleanup on delete (**inferred:** removes `rezlive_*` options / temp products).
- **Dependency bootstrap:** `vendor/autoload.php` (Composer; `composer.json` requires `dompdf/dompdf:^2.0`), and the sub-plugin loader `seat-planner/includes/load.php` (confirmed).
- **Load order (inferred):** main file → Composer autoload (dompdf) → register admin settings page (`page=es-booking`, `admin.js:447`) → register front-end shortcode/widget + AJAX + cron → include `seat-planner/` which self-registers its WooCommerce integration on `plugins_loaded`/`woocommerce_init`.
- **Admin settings page slug:** `es-booking` (body class `toplevel_page_es-booking`, `admin.js:441,447`).
- **Public rewrite endpoint:** `/es-booking-widget/` for iframe/JS embeds (`admin.js:301`).

### 3.3 EXTERNAL API INTEGRATIONS — **PRIORITY SECTION**

**Provider: Rezlive.com (hotel/accommodation inventory). This is the only outbound integration.**

| Attribute | Value / Evidence |
|---|---|
| **Base endpoint** | `rezlive_xml_action_base` = `http://xmlhub.rezlive.com/simulator.php/action/` (stored option, observed via MCP). **⚠ Plaintext HTTP, and the path is the Rezlive *simulator* (sandbox), not production `xmlhub.rezlive.com` live action base.** |
| **Protocol/shape** | XML action API ("XML" throughout code/readme). Server-side PHP composes the XML request and parses XML/`SimpleXML` responses **(inferred)**; the browser only ever talks to `admin-ajax.php`. |
| **Auth method** | Header/field triplet **`x-api-key` + `AgentCode` + `UserName`** plus a **password** (`admin.js:186` status text "Please fill in x-api-key, AgentCode, and UserName"; field names `rezlive_xml_api_key`, `rezlive_agent_code`, `rezlive_username`, `admin.js:22,360`). |
| **Where credentials are stored** | **WordPress options, plaintext, autoloaded** (retrieved verbatim via MCP — see §8 for the exact values). Keys: `rezlive_xml_api_key`, `rezlive_agent_code`, `rezlive_username`, `rezlive_password`. |
| **Operations** (each is a WP AJAX action that proxies to Rezlive server-side) | `rezlive_search_hotels` (`src/booking.js:2567`), `rezlive_get_hotel_details` (`:3907`,`:5967`), `rezlive_prebook_check` (`:5656`), `rezlive_cancel_booking` (`assets/js/booking-history-admin.js:272`), `rezlive_get_booking_details` (`booking-history-admin.js:202`), `rezlive_get_cancellation_policy_after_booking` (`booking-history-admin.js:145`); plus a location autosuggest guarded by `rezlive_loc_nonce`. **(inferred:** a `book`/confirm call fires on Woo order completion — the booking-history panel can later cancel real bookings.) |
| **Request shape (search)** | `checkin, checkout, adults, children, rooms, guest_nationality, city_id, country_code, child_ages, hotel_ratings[], board_basis[], max_price, search_currency='AED', room_allocations(JSON), hotel_ids/rezlive_search_hotel_ids, rezlive_hotel_find_action` (`src/booking.js:2566-2606`). For packages the search is constrained to fixed `hotel_ids` with `find-hotel-action=findhotelbyid` (F1 product carries `data-hotel-ids="104420,104419,153870,209552"`, `data-package-product-id`). |
| **Response shape (search)** | `{success, data:{search_session_id, currency, country_code, city_id, guest_nationality, checkin, checkout, rooms, adults, children, hotels:[…]}}` (`src/booking.js:2619-2640`). |
| **Pre-book (price lock)** | Request: `hotel_id, search_session_id, checkin, checkout, currency, guest_nationality, country_code, city_id, total_price, room_details(JSON)` (`src/booking.js:5653-5668`). Response may contain `rate_change{rate_changed, booking_before, booking_after, difference, currency}` → user must accept the new fixed price (`assets/js/rate-change-modal.js:24-73`). |
| **Trigger** | User-driven **AJAX on page interaction** (search/select/continue) and **admin action** (booking history cancel/details). **No cron drives Rezlive booking calls.** |
| **Caching strategy** | A **`search_session_id`** token returned by search is replayed to details/pre-book (`src/booking.js:2621`), i.e. server-side session/transient keying **(inferred)**. `rezlive_api_logging_enabled=1` implies request/response logging (file or table — **inferred**). No client-side cache. |

**Cron related to this integration:** `rezlive_cleanup_old_products` — daily (observed in live scheduler, next run recorded). **(inferred:** deletes the transient/temporary WooCommerce hotel/package products created to represent a specific Rezlive rate so a hotel line can enter the cart.)

**Still no XS2Event / Platinumlist / ticket-inventory API** — searched every readable asset and page; zero matches.

### 3.4 WORDPRESS FOOTPRINT
- **Custom post types / taxonomies:** none of the plugin's own are REST-exposed. The seat sub-plugin registers a WooCommerce **auditorium/seat product** behaviour via product-type filters, not a new CPT (`seat-planner/includes/woocommerce/product/…`). Temporary **`product`** posts are created to carry live hotel rates **(inferred, see cleanup cron)**.
- **Custom DB tables (inferred):** likely a bookings/log table (the booking-history admin lists bookings and `rezlive_api_logging_enabled` suggests a log store). Could not confirm `dbDelta`/`CREATE TABLE` without PHP source — **flag for manual review.**
- **Options (`rezlive_*`, observed via MCP):** `rezlive_agent_code`, `rezlive_username`, `rezlive_password`, `rezlive_xml_api_key`, `rezlive_xml_action_base`, `rezlive_test_mode` (empty), `rezlive_api_logging_enabled`, `rezlive_refund_eligibility_buffer_days` (=2), `rezlive_hotel_confirmation_pdf_template` (dompdf HTML with `{{handlebars}}`-style tokens + `filename` pattern `hotel-confirmation-{{order_number}}.pdf`), `rezlive_widget_style` (colors/font/radius), `rezlive_amenity_icons` (label/value/icon mapping).
- **Post/order meta (inferred):** per-order Rezlive booking id/status, room + guest payloads, cancellation policy snapshot, prebook price — consumed by the booking-history and cancellation-policy UIs.
- **Shortcodes:** `[rezlive_booking]` (readme.txt) renders the hotel widget; seat sub-plugin adds `[stachesepl_seat_planner]`, `[stachesepl_add_to_cart]`, `[stachesepl_count]` (`seat-planner/includes/shortcodes/…`).
- **Blocks/widgets:** cancellation-policy UI integrates with **WooCommerce cart *blocks*** (`assets/js/cancellation-policy-modal.js:348` targets `.wc-block-cart-item__product-name`).
- **REST routes:** none registered (no namespace in `/wp-json/`). Uses `admin-ajax.php` exclusively.
- **Cron:** `rezlive_cleanup_old_products` (daily). Seat sub-plugin ships "check double-booking" / "check ghost-booking" tools (`seat-planner/includes/tools/…`) that may schedule work **(inferred)**.
- **AJAX handlers:** the six `rezlive_*` actions in §3.3, plus seat-planner's own AJAX (`seat-planner/includes/ajax/class.ajax.php`).

### 3.5 WOOCOMMERCE COUPLING — **DEEP**
Two distinct, both deep, couplings:

**(a) Rezlive hotel engine (own code):**
- Creates/updates **temporary hotel products** to represent a chosen live rate, adds the hotel line to the cart, and **fixes the price at pre-book** (supplier can change price → user must accept, `rate-change-modal.js`). The pending rate change is carried across the cart redirect via `sessionStorage` key `expatsport_f1_pending_rate_change` (`rate-change-modal.js:7`).
- Injects **cancellation-policy** buttons into cart/checkout (classic and **block** cart), computing refund windows from Rezlive policy dates minus `rezlive_refund_eligibility_buffer_days` (`cancellation-policy-modal.js:175-259,334-366`).
- Booking, cancellation and refund-eligibility are managed against Rezlive from the order (booking-history admin).

**(b) Stachethemes Seat Planner (vendored):** owns a WooCommerce **product type** with filters/traits across the **entire order lifecycle** — cart operations, cart validation, cart timer (seat hold), checkout, order status, order item meta, order queries, price, duplicate handling, shop-order admin, custom HTML **email** (`seat-planner/includes/woocommerce/product/filters/*` and `…/class.custom-html-email.php`).

Verdict: **deep** — creates/modifies products, mutates cart & pricing, participates in checkout/order status, and sends order emails.

### 3.6 THIRD-PARTY SIDE EFFECTS
- **Outbound HTTP to `xmlhub.rezlive.com`** for all booking operations (search/details/prebook/book/cancel/policy).
- **PDF generation** of a branded hotel voucher via **dompdf** (`vendor/dompdf`, `composer.json`), templated by option `rezlive_hotel_confirmation_pdf_template`; `debug-pdf.html` (a rendered sample, "Hotel Booking Voucher — RZL-987654") is shipped and publicly served.
- **Emails:** hotel voucher email (**inferred**) and seat-planner's custom WooCommerce order emails (`class.custom-html-email.php`).
- **QR codes** generated for seat tickets (`seat-planner/libs/php-qrcode`, `seat-planner/includes/class.qrcode.php`).
- **API logging** to disk/DB when `rezlive_api_logging_enabled=1` (**inferred**).
- No Zoho/CRM push originates in these plugins (site-wide Zoho is a separate CF7 plugin).

### 3.7 FRONT-END SURFACE
- **Own assets:** `assets/js/booking.js` (~219 KB minified; source `src/booking.js` ~294 KB) — the hotel-search SPA; `assets/css/booking.css` (~121 KB) + `assets/css/rezlive-tailwind.css` (Tailwind build) + `assets/css/cancellation-policy-modal.css` + `assets/css/rate-change-modal.css`; `assets/js/cancellation-policy-modal.js`, `assets/js/rate-change-modal.js`, `assets/js/booking-history-admin.js`, `assets/js/admin.js`.
- **Seat-planner front assets:** e.g. `seat-planner/assets/front/cart_timer/cart-timer.css`, `…/front-compat-mode/add_to_cart/add-to-cart.css` (both observed loading on the live product page).
- **Localized globals:** `rezlive_ajax` (`ajax_url`, `nonce`, `refundEligibilityBufferDays`, `amenityIcons`, `minimumStayNights`, `dateRangeLocale`, `loading_text`), `rezliveCancellationPolicy`, `rezliveRateChangeModal`.
- **Pages likely dependent:** every WooCommerce **cart & checkout** page (cancellation-policy + rate-change modals, seat cart timer), the **F1 package product** `/product/f1-abu-dhabi-hill-ticket/` (renders the `#f1RezliveWrap` hotel widget), any page using `[rezlive_booking]` or the `[stachesepl_*]` seat shortcodes, the **My-Account/booking-history** admin/user views, and the `/es-booking-widget/` embed endpoint.

### 3.8 CODE QUALITY & RISK (es-booking) — see consolidated §8.

---

## 4. Cross-plugin & theme coupling (documented dependency)

The end-to-end "F1 ticket + mandatory 2-night hotel" journey is a **three-way** collaboration; the **`expatsport` theme is the glue**:

1. **`adgp`** renders the ticket list. A hotel-bundled ticket's Buy button redirects to the package product URL with `?adgp_qty=` and `?adgp_section=` (`adgp/assets/js/frontend.js:373-394`).
2. On the product page, **`adgp/assets/js/hotel-landing.js`** reads those query args and drives **theme** functions `f1SetQty`, `f1GoStep(2)`, `f1UpdateSummary`, and dispatches the custom event `expatsportTicketQtyChanged` (`hotel-landing.js:22-66`). The product markup exposes `#f1RezliveWrap` with `data-package-product-id`, `data-ticket-unit-price`, `data-hotel-ids`, `data-find-hotel-action="findhotelbyid"` (live product HTML).
3. **`es-booking`** renders the hotel search widget inside `#f1RezliveWrap`, runs the Rezlive search/pre-book, and on "Continue" dispatches `rezliveBookingContinue` with the full hotel+room+guest payload (`es-booking/src/booking.js:5762`).
4. The **theme** listens for `rezliveBookingContinue` (`f1AddToCart`), adds the hotel line to the Woo cart, and — if pre-book returned a rate change — stores `expatsport_f1_pending_rate_change` in `sessionStorage` so `es-booking/assets/js/rate-change-modal.js` can show the confirmation after the cart redirect.

**Implication for a rebuild:** the theme currently owns the ticket-qty↔hotel-qty synchronization, the add-to-cart of the hotel line, and the cross-page rate-change handoff. A clean rebuild must either keep an equivalent glue layer or absorb it into one plugin. Also note `adgp/assets/js/frontend.css` and the F1 templates live partly in the theme (`themes/expatsport/assets/css/f1-style.css`, `booking-flow.css`).

---

## 5. Bundled third-party components (important for licensing & rebuild)

- **Stachethemes Seat Planner** — a **commercial** plugin vendored wholesale into `es-booking/seat-planner/` (~50k files; its `package.json` declares React 19/MUI 6/`@tanstack/react-query`/`html5-qrcode`/`react-router`, and `do-pot` targets `stachethemes-seat-planner.pot`). This is a separate product with its own update/licensing lifecycle; shipping it inside another plugin means **no upstream security updates** and a licensing question.
- **dompdf ^2.0** (`vendor/dompdf`) — PDF voucher rendering. dompdf 2.x has a history of SSRF/RCE advisories; verify `isRemoteEnabled` is off and the template cannot embed attacker-controlled URLs.
- **php-qrcode** (`seat-planner/libs/php-qrcode`) — QR ticket generation.
- **Shipped build tooling in production:** `composer.phar`, `node_modules/` (2,972 files in `es-booking`, ~49,572 in `seat-planner`), `src/booking.js`, `webpack.config.js`, `tsconfig.json`, `jest.config.js`, `build.sh` — none of which should be on a live server.

---

## 6. REBUILD SPEC (clean rewrite, behaviour-equivalent)

### 6.1 Component A — F1 Ticket Catalogue (replaces `adgp`)
- **Inputs:** admin-managed ticket records: `name, group/category, grandstand, session, price, original_price, hide_price, availability(on_sale|coming_soon|sold_out), qty_available, max_per_order, amenities[{label,icon}], gallery[], long-form HTML (description / race info / programme), with_hotel(bool), hotel_product_id, hotel_qty_enabled, hotel_section_anchor`; plus a global content/config record (section title, notice, currency, VAT label, map toggle, side images, `redirect_after_add`).
- **Data model:** one `ticket` custom post type (+ post meta) or one custom table; one settings option. Each ticket references a WooCommerce product (simple/variable) for actual pricing/stock.
- **Outputs:** a filterable ticket list (facets: grandstand, session, category), amenity chips, VAT label, an optional venue map with section highlight, and a Buy action. Buy = AJAX add-to-cart (nonce-protected) → `{message, redirect}`; hotel tickets redirect to the package product carrying qty + section anchor.
- **Sync cadence:** none (manual inventory). Stock/price come from WooCommerce in real time.
- **Display components:** ticket-list SPA (or server-rendered + progressive JS), settings screen, ticket editor with gallery + amenities repeater.

### 6.2 Component B — Rezlive Hotel Engine (replaces `es-booking`'s own code)
- **Inputs:** Rezlive credentials (`x-api-key`, `AgentCode`, `UserName`, password) stored **encrypted / in constants or a secrets store, never plaintext autoloaded options**; the **production** action base over **HTTPS**; per-search params (dates, occupancy, nationality, city/country or fixed `hotel_ids`, ratings, board basis, price cap, currency); package binding (`package_product_id`, fixed `hotel_ids`, `find-hotel-action`).
- **Data model:** a first-class **Booking** entity (own table): search token, hotel, rooms, guests, prebook price, currency, cancellation-policy snapshot, Rezlive booking id, status, order id, refund-eligibility timestamp. A short-lived **rate cache** keyed by `search_session_id`. An **API log** table.
- **Sync cadence:** real-time AJAX for search/details/pre-book; **book** on Woo order payment; **cancel/refund** on admin/customer action; a daily cleanup of expired temp rate products/tokens (replaces `rezlive_cleanup_old_products`).
- **Server operations to reimplement:** `searchHotels`, `getHotelDetails`, `preBook` (returns fixed price + `rate_change`), `book`, `getBooking`, `getCancellationPolicy`, `cancelBooking`; all XML compose/parse server-side; all secrets server-only.
- **WooCommerce integration:** represent the selected rate as a cart line (custom line-item data rather than throwaway products if possible), lock price at pre-book, surface cancellation policy in classic + block cart, generate the **PDF voucher** (templated, tokenized) and email it on order completion, and manage refund eligibility using a configurable buffer.
- **Display components:** the multi-step hotel search/select/guest/review widget, the rate-change modal, the cancellation-policy modal, the booking-history (view/cancel) panel, and the embeddable `/…-widget/` endpoint.

### 6.3 Component C — Seat/Auditorium bookings (currently Stachethemes)
Decision point, not a from-scratch spec: either **license Stachethemes Seat Planner properly and install it as its own plugin** (recommended — do not re-vendor it), or scope a dedicated seat-map project. Requirements it currently satisfies: seat-map product type, seat hold/cart timer, checkout/cart validation, order item seat meta, QR e-tickets, custom order emails, double/ghost-booking tooling.

### 6.4 Component D — Glue layer
Reproduce ticket-qty↔hotel-qty sync, the hotel add-to-cart on "continue", and the cross-page rate-change handoff — ideally **inside the hotel plugin** (via a documented JS API + events) so the site no longer depends on bespoke theme functions (`f1SetQty`, `f1GoStep`, `f1AddToCart`).

---

## 7. ESTIMATE (AI-assisted rebuild, developer-days)

Effort is expressed as developer-days assuming AI-assisted implementation; ranges reflect unknowns hidden in the unreadable PHP (booking table schema, exact Rezlive XML contract).

| Component | Scope | Est. (dev-days) |
|---|---|---|
| A. F1 ticket catalogue (`adgp` replacement) | CPT/table + settings, ticket editor (gallery/amenities), filterable list SPA, add-to-cart + hotel redirect, map highlight | **4–6** |
| B. Rezlive hotel engine — API client | Auth, XML compose/parse for 7 operations against **production** endpoint, session/rate cache, logging, error handling | **6–9** |
| B. Rezlive hotel engine — Woo + UI | Multi-step widget, pre-book price-lock + rate-change modal, cancellation-policy (classic+block cart), cart line + PDF voucher + email, booking-history/cancel, refund-eligibility | **8–12** |
| C. Seat/auditorium | *Integrate licensed Stachethemes as its own plugin* (config + templates) | **2–4** *(license path)* / **20+** *(full custom rebuild — not recommended)* |
| D. Theme glue layer | qty sync, hotel add-to-cart, cross-page rate-change handoff, remove theme coupling | **2–3** |
| Cross-cutting | Secrets migration, data migration from existing bookings/options, security hardening (§8), QA against Rezlive sandbox→prod, deployment | **4–6** |
| **Total (license Seat Planner path)** | | **≈ 26–40 dev-days** |

The single biggest risk to these numbers is the **Rezlive XML contract**: it is not readable in this audit and the site is currently pointed at the *simulator*. Obtaining Rezlive's XML API spec (and confirming production credentials/endpoint) is a prerequisite; without it, Component B could grow materially.

---

## 8. CONSOLIDATED CODE QUALITY & RISK

**Security — high priority**
1. **Public source exposure.** `/wp-content/plugins/` has directory auto-indexing on; the full file trees, `readme.txt`, `composer.lock`, `package.json`, and **un-minified** `src/booking.js` are downloadable anonymously. Disable auto-index and block dev files.
2. **Plaintext credentials in autoloaded options.** Retrieved verbatim through the site's own connector:
   - `rezlive_password` = `a3jyXH$VCQ3ewF$`
   - `rezlive_xml_api_key` = `5bdc06fc10e37289412a0ca79066fa34`
   - `rezlive_agent_code` = `CD148404`
   - `rezlive_username` = `es-sportXML`
   Any component (or connector) that can read options can exfiltrate these. **Rotate the Rezlive credentials and move them to encrypted storage / constants.**
3. **Production pointed at the Rezlive *simulator* over plaintext HTTP.** `rezlive_xml_action_base` = `http://xmlhub.rezlive.com/simulator.php/action/` with `rezlive_test_mode` empty. Either real bookings are hitting a sandbox, or live booking traffic (with credentials) is sent unencrypted. Confirm intended mode; switch to the **HTTPS production** action base for go-live.
4. **`debug-pdf.html`** (dev artifact) is shipped and publicly served.
5. **`node_modules/`, `composer.phar`, `webpack/ts/jest` configs** shipped to production — unnecessary attack surface and multi-MB bloat.
6. **Vendored commercial plugin** (Stachethemes) receives **no upstream security updates**; **dompdf 2.x** must be checked for `isRemoteEnabled=false`.

**Operational / correctness**
7. **Duplicate install:** the plugin registry lists **two** "ES Sports Booking v1.0.16" entries (one active, one inactive) — a leftover/duplicate plugin folder. Remove the dormant copy to avoid activation ambiguity.
8. **Version drift:** `build.sh` VERSION `1.0.13`, `readme.txt` Stable tag `1.0.15`, live registry `1.0.16`.
9. **Staging URL** persisted in `adgp_settings.side_image_1_link` (`stg-26.es-sport.ae`).
10. **Raw-HTML injection** of admin ticket content (`adgp/assets/js/frontend.js:129-152`) — safe only while editing is restricted to trusted roles.

**Environment compatibility**
11. Running on **PHP 8.5** and **WP 7.0 / WooCommerce 10.9**. `readme.txt` claims "Tested up to 6.4 / Requires PHP 7.4"; dompdf 2.x and the seat-planner React stack should be validated on PHP 8.5. WooCommerce **HPOS/order-storage** compatibility of the seat-planner order-query/order-status filters must be verified against Woo 10.x — a likely breakage point on future upgrades.

**Items that require PHP source to close (flag for manual review):** exact activation/deactivation hooks, any `CREATE TABLE`/`dbDelta` (booking + log tables), nonce/capability checks on the `rezlive_*` and `adgp_*` AJAX handlers, the precise Rezlive XML request/response schema, and whether the Woo order-completion "book" call and voucher email exist as inferred.

---

*End of report.*
