# PLUGIN_AUDIT_V2.md — Source-Grounded Follow-up (BLOCKED: source not in workspace)

**Status:** ⛔ **Cannot complete tasks 1–9 as specified — the PHP source is not present in this environment.**
**Date:** 2026-08-19 · **Mode:** read-only, nothing modified.

This document is deliberately **not** a fabricated source-grounded audit. Seven of the nine tasks (Rezlive XML schemas, PHP AJAX handlers, cleanup criteria, booking lifecycle, CPT registration args, duplicate diff, Seat Planner boundary, PHP security pass) require reading the actual `.php` files. Those files do not exist anywhere in this workspace or VM, and I will not invent `file:line` citations for source I cannot read. Below I (a) prove the source is absent, (b) record the **genuinely new ground truth** I *could* obtain from live production and shipped client assets since v1, (c) resolve the subset of v1 inferences that live data alone settles, and (d) give a precise, per-task "what I need to unblock" checklist so the rest can be finished in one pass once the source is added.

---

## 0. Evidence that the described source is not present

The task states the source is in `/adgp/`, `/es-booking/`, `/es-booking-duplicate/`, `/expatsport-js/`. It is not:

- `ls /adgp /es-booking /es-booking-duplicate /expatsport-js` → **all "No such file or directory."**
- Filesystem-wide search for the directories (`find / -type d -iname '*es-booking*' -o -iname '*adgp*' -o -iname '*expatsport*' -o -iname '*seat-planner*'`) → **no results** outside my own prior download cache `/tmp/dl/`.
- Filesystem-wide search for PHP source signatures (`grep -rIl --include=*.php -e "rezlive_xml_action_base" -e "register_post_type" -e "adgp_add_to_cart" /`) → **zero `.php` files.**
- `grep -rIl "rezlive" /` → matches only my own artifacts (`/workspace/PLUGIN_AUDIT.md`, `/tmp/*.txt`, `/tmp/probe.py`), **no plugin source.**
- Workspace tree = `README.md` + `PLUGIN_AUDIT.md` only. `git fetch --all` → branches `main` and the two `cursor/…` audit branches; **no branch, stash, or PR ref contains the plugin source.**
- No environment setup is in progress (`/tmp/cursor/async-install/` and `/tmp/cursor/start-user/` are empty), so nothing is still being copied in.
- The WordPress connector (`royal-wordpress`) exposes **no file/source-read tool** (searched its catalog for `file|source|code|read|content|eval|exec|php|download` → no matches). PHP served over HTTP executes and returns an empty body, so the live site cannot yield source either.

**Conclusion:** the intended step of dropping the real source into the workspace did not happen in this run. Everything below labelled from live production or shipped assets is real; everything requiring PHP is marked **BLOCKED**.

---

## 1. New ground truth obtained from live production (real, not inferred)

These were retrieved this session via the WP connector and the publicly-served page HTML, and they **correct or sharpen** parts of v1.

### 1.1 The F1 package ↔ hotel binding is an **ACF flexible-content block on the WooCommerce product**, not plugin postmeta
Post meta of product **6949** ("Abu Dhabi GP Abu Dhabi Hill ticket + Hotel", `/product/f1-abu-dhabi-hill-ticket/`), read live:

| Meta key | Value | ACF field key |
|---|---|---|
| `contents` | `a:1:{i:0;s:40:"ecommerce_package_with_hotel_steps_block";}` | `field_66a9ceaf582a1` |
| `contents_0_hotel_country_code` | `AE` | `field_6a662e1a588b7` |
| `contents_0_hotel_city_id` | `967` | `field_6a662e40588b8` |
| `contents_0_hotel_hotel_required` | `1` | `field_6a662e60588b9` |
| `contents_0_hotel_minimum_stay` | `2` | `field_6a662e7d588ba` |
| `contents_0_hotel_minimum_rooms_per_ticket` | `1` | `field_6a662e97588bb` |
| `contents_0_hotel_maximum_guests_per_room` | `` (empty) | `field_6a662eaa588bc` |
| `contents_0_hotel_hotel_ids` | `104420, 104419, 153870, 209552` | `field_6a662ebd588bd` |
| `product_header_package_link` | `` | `field_67d93bbd91c53` |
| `product_cancellation_policy` | `` | `field_67cfe6fb2aefd` |
| `product_min_quantity` / `product_max_quantity` / `quantity_multiply` | `` | `field_67d922c31b000` / `…d21b001` / `field_6883579a27c0f` |

**Interpretation (grounded):** the `data-*` attributes on `#f1RezliveWrap` that v1 saw in HTML (`data-hotel-ids`, `data-minimum-stay`, `data-min-rooms-per-ticket`, `data-find-hotel-action`) are populated from these **ACF fields**, rendered by the theme's `ecommerce_package_with_hotel_steps_block`. So the hotel constraints are **theme/ACF-owned configuration on the product**, and `es-booking`'s JS merely *reads* them (`es-booking/src/booking.js:2589-2606`). This corrects v1's guess that es-booking creates/owns the package binding — the binding is authored in ACF on the product. (The `contents_0_hotel_hotel_ids` value `104420, 104419, 153870, 209552` matches the widget's `data-hotel-ids` exactly.)

### 1.2 Package "ticket" price is a plain WooCommerce price; `adgp` `currency_label` is display-only
Product 6949: `_regular_price = 1800`, `_price = 1800`, `_tax_status = taxable`, `_manage_stock = no`, `_stock_status = outofstock`. So the ticket unit price (`data-ticket-unit-price="1800"` seen in v1) is the WooCommerce `_price`; `adgp_settings.currency_label = "AED"` is a **label only**, confirming v1 §2.5. Hotel cost is added as a separate cart line, not merged into this price.

### 1.3 es-booking credential/config option keys (exact names — where credentials live in `wp_options`)
Retrieved verbatim via the connector (these are **not** redacted by `wp_get_plugin_settings`, itself a finding). Look for these keys in `wp_options`:

`rezlive_xml_api_key`, `rezlive_agent_code`, `rezlive_username`, `rezlive_password`, `rezlive_xml_action_base`, `rezlive_test_mode`, `rezlive_api_logging_enabled`, `rezlive_refund_eligibility_buffer_days`, `rezlive_hotel_confirmation_pdf_template`, `rezlive_widget_style`, `rezlive_amenity_icons`.

- **Simulator-vs-live switch is option-driven, not a constant:** `rezlive_xml_action_base` currently = `http://xmlhub.rezlive.com/simulator.php/action/` (plaintext HTTP, sandbox), and a companion `rezlive_test_mode` option exists (currently empty). The *value* of the base URL is what points at the simulator. **How the PHP consumes `rezlive_test_mode` vs `rezlive_xml_action_base` still requires source** (e.g. whether test mode overrides the base, appends a flag, or is vestigial).
- `rezlive_refund_eligibility_buffer_days = 2` (consumed client-side at `es-booking/assets/js/cancellation-policy-modal.js:11,186-188`).

### 1.4 Registry facts confirmed (ground truth)
- **Only one custom cron:** `rezlive_cleanup_old_products`, daily. No pull/sync cron → Rezlive availability is fetched live per request. (Matches the task's stated ground truth and v1's cron dump.)
- **`ticket` CPT is private:** the connector rejects `post_type: ticket` and `post_type: adgp_ticket` with "Invalid or non-public post type," consistent with `public=false`. (Exact registered slug and args still need source.)
- **`adgp` registers no REST route and no cron** (confirmed against live `/wp-json/` and the cron dump in v1).
- **Duplicate install exists:** the plugin registry lists **two** "ES Sports Booking v1.0.16" entries, one active + one inactive (v1 §8). The second folder's on-disk name/contents are not observable here.

---

## 2. Resolution of v1 "(inferred)" items — as far as live data allows

`file:line` below refer to the **shipped client assets** (real, publicly served, mirrored in my cache); PHP-dependent rows are explicitly **BLOCKED**.

| # | v1 inference | Disposition now | Evidence |
|---|---|---|---|
| 1 | adgp `fetch()` only hits own `admin-ajax.php` (no third-party) | **CONFIRMED** | `adgp/assets/js/frontend.js:438` targets `adgpData.ajaxUrl`; no external host anywhere in assets |
| 2 | No XS2Event/Platinumlist/ticket-inventory feed | **CONFIRMED** (client + live pages) | full-text search of all assets/pages = 0 matches; F1 ticket data ships inline as `adgpData.tickets` |
| 3 | `adgp` registers no cron, no REST | **CONFIRMED** | live cron dump + `/wp-json/` namespaces |
| 4 | `ticket` CPT is private | **CONFIRMED** | connector rejects the type as non-public (§1.3) |
| 5 | Hotel/package binding config | **CORRECTED** — it's **ACF on the product**, theme-rendered, es-booking reads it | product 6949 meta (§1.1); `es-booking/src/booking.js:2589-2606` |
| 6 | `currency_label` is display-only | **CONFIRMED** | product `_price=1800` vs `adgp_settings.currency_label="AED"` (§1.2) |
| 7 | Rezlive creds are plaintext autoloaded options | **CONFIRMED** | option values returned unredacted (§1.3, v1 §8) |
| 8 | Six `rezlive_*` AJAX actions proxy to Rezlive | **Action names CONFIRMED; server proxy BLOCKED** | actions at `src/booking.js:2567,3907,5656`, `booking-history-admin.js:145,202,272`; handler bodies are PHP |
| 9 | `search_session_id` implies server-side session/transient cache | **Partially** — token flow CONFIRMED client-side; cache mechanism **BLOCKED** | token set/replayed `src/booking.js:2621,5657` |
| 10 | Temp Woo products represent live rates; cleanup cron removes them | **Cron EXISTS (confirmed); deletion criteria BLOCKED** | cron `rezlive_cleanup_old_products` present; criteria in PHP |
| 11 | Book call fires on Woo order completion; refund lifecycle | **BLOCKED** | server-side only |
| 12 | Bookings/log DB table exists | **BLOCKED** (no `dbDelta` visible; `rezlive_api_logging_enabled=1` only hints) | PHP required |
| 13 | dompdf voucher generated + emailed | **Template CONFIRMED; generation/email path BLOCKED** | option `rezlive_hotel_confirmation_pdf_template` + `debug-pdf.html` sample; dompdf in `composer.json` |
| 14 | Seat Planner owns Woo order lifecycle | **Structure CONFIRMED from file tree; interface details BLOCKED** | `es-booking/seat-planner/includes/woocommerce/...` paths (v1 §5) |
| 15 | `[rezlive_booking]` shortcode; `/es-booking-widget/` endpoint | **From readme/admin.js; registration BLOCKED** | `readme.txt`; `admin.js:301` |
| 16 | Theme glue (`f1AddToCart`/`f1GoStep`) wires adgp↔es-booking | **Client wiring CONFIRMED; function bodies + AJAX handlers BLOCKED** | `adgp/assets/js/hotel-landing.js:22-66`; `es-booking/src/booking.js:5762`; `rate-change-modal.js:7`. Definitions are in LiteSpeed-combined theme JS (not in `/expatsport-js/` here) |

**Net:** ~9 of 16 inferences are now settled with real evidence; the remaining ~7 are genuinely gated on the PHP source.

---

## 3. Per-task disposition and exact unblock requirement

| Task | Can I do it now? | Exact source needed to complete |
|---|---|---|
| **1. Resolve every "(inferred)"** | Partially (table in §2) | All `adgp/**.php` and `es-booking/**.php` (excl. `seat-planner/`) |
| **2. Rezlive contract (XML schemas, base-URL switch mechanism, Woo mapping, errors/timeouts/retries, cleanup criteria, booking lifecycle)** | Option keys + endpoint value only (§1.3) | `es-booking/includes/**` — specifically the API-client class that builds/sends XML and parses responses, the WC order hooks (`woocommerce_order_status_*`/`woocommerce_payment_complete`), and the `rezlive_cleanup_old_products` cron callback |
| **3. ADGP data model (CPT args, all postmeta keys, Woo link, templates/shortcodes)** | Blocked (CPT private → not readable via connector; no export) | `adgp/adgp.php` (`register_post_type`), the ticket meta-box save handler, and `adgp/templates/**` + the shortcode registration |
| **4. Theme glue map (end-to-end, handlers located in plugin source)** | Client half partially (§2 row 16) | `/expatsport-js/` (real theme JS with `f1AddToCart`/`f1GoStep` bodies) **and** the `wp_ajax_adgp_add_to_cart` + `rezlive_*` handler PHP |
| **5. Duplicate diff** | Blocked | Both `es-booking/` and the second install's directories (couldn't be located here) |
| **6. Seat Planner boundary (our code → their hooks/functions)** | Blocked | `es-booking` custom PHP that calls into `seat-planner` (grep our code for `Stachesepl`/`stachesepl_`/`do_action`/`apply_filters`/direct class calls) |
| **7. Security pass (custom code only)** | Blocked | All `adgp/**.php` + `es-booking/**.php` excluding `seat-planner/` |
| **8. Rebuild spec v2** | Draftable, but the Rezlive-client section is only accurate once task 2 is known | Same as task 2 (to specify the XML client precisely) |
| **9. Revised estimate** | Provisional only | Depends on task 8 |

---

## 4. What to do to unblock (single action)

Add the real plugin source to the workspace (any one of):
1. Commit the four folders to this branch / a branch I can fetch, **or**
2. Provide a zip/tarball path on the VM, **or**
3. Copy them under `/workspace/` (e.g. `/workspace/adgp/`, `/workspace/es-booking/`, `/workspace/es-booking-duplicate/`, `/workspace/expatsport-js/`).

The most load-bearing files for the priority tasks, in order:
1. `es-booking/includes/**` — the Rezlive API client + WC order hooks + the cleanup-cron callback (unblocks task 2, the priority).
2. `adgp/adgp.php` + `adgp/templates/**` (unblocks task 3).
3. `/expatsport-js/**` (unblocks the client half of task 4; its AJAX targets are already located in the plugin PHP above).
4. Both `es-booking` installs (unblocks task 5).

Once present, I can complete all nine tasks in one pass with real `file:line` evidence and supersede v1 §9 with Rebuild Spec v2. No black-box re-derivation will be needed.

---

## 5. Note on obfuscation / encoding

Across everything readable in v1 and this session, **no obfuscated, base64-packed, or ionCube-encoded code** was found in the custom plugins. Production JS is standard minified or shipped as readable source. (This cannot be re-verified for the PHP until the source is provided; flagged so it is checked when the source lands.)

---

*Blocked pending source. No files were modified. When the source is added, this file will be superseded by the full source-grounded PLUGIN_AUDIT_V2.*
