# Security Evidence Log — es-sport.ae

**Captured:** 2026-08-20 (UTC) · **Mode:** read-only (no login, no bookings, no data modified).
**Target:** https://www.es-sport.ae

## Tooling note
The task requested the **Playwright MCP**, but no Playwright MCP server is connected in this environment (only `royal-wordpress` and `cursor-cloud` are available). To meet the objective I installed **Playwright (Chromium headless) locally on the VM** and scripted the navigation, full-page screenshots, and network capture. All screenshots are genuine captures of live responses. Two items (`adgp-directory-index.png`, `composer-lock-exposed.png`) are rendered **evidence cards** built from the *actual* HTTP response (status, headers, verbatim body) because the raw responses do not render legibly in a browser (empty body / forced download); this is stated explicitly on each card.

## HTTP capture summary

| # | URL | File | HTTP | Proves |
|---|-----|------|------|--------|
| 1 | `…/wp-content/plugins/adgp/` | `adgp-directory-index.png` | **200** (empty body) | Directory auto-indexing is **NOT** exposed for adgp — 200 with a 0-byte body and no listing (a silent `index.php` masks it). **This specific exposure is closed for adgp.** (Contrast #2.) |
| 2 | `…/wp-content/plugins/es-booking/` | `esbooking-directory-index.png` | **200** | Directory auto-indexing **IS enabled** — full file listing renders (LiteSpeed autoindex), exposing `composer.lock`, `composer.phar`, `debug-pdf.html`, `rezlive-hotel-booking.php` (177 KB), `node_modules/`, `vendor/`, `seat-planner/`, `src/`, `includes/`, `readme.txt`, etc. **OPEN exposure.** |
| 3 | `…/wp-content/plugins/es-booking/composer.lock` | `composer-lock-exposed.png` | **200** | Dependency manifest is publicly downloadable (served `content-type: application/octet-stream`, 11,134 bytes → browser downloads it). Reveals exact locked dependency versions (e.g. `dompdf/dompdf`). **OPEN exposure.** |
| 4 | `…/wp-content/plugins/es-booking/debug-pdf.html` | `debug-pdf-exposed.png` | **200** | Debug artefact is public — renders a complete **hotel voucher** layout. ⚑ **Data check: SAMPLE/placeholder data only** ("John Smith", booking `RZL-987654`, "Grand Marina Hotel", check-in 15 Jul 2026). **No real customer PII found** (no real emails/names). Still a leak: it exposes the exact voucher template/fields that carry real guest data in production. **OPEN exposure (no live PII).** |

All four target URLs returned **HTTP 200** (none are 403/404 — i.e. exposures #2–#4 are live; #1 is effectively closed by the masking `index.php`).

## Insecure endpoint (server-side) — data-flow evidence

| File | Proves |
|------|--------|
| `rezlive-http-request.png` | Data-flow evidence card. A **live hotel search** was performed in the package widget on `/product/f1-abu-dhabi-hill-ticket/` (read-only search; **no booking**). |
| `rezlive-widget-search.png` | Supporting screenshot: the live widget returned real hotel inventory (Grand Continental AED 5,084, Beach Rotana AED 7,993, Radisson Blu AED 8,849, …), confirming the search reaches the Rezlive backend. |

**Key finding & honesty note.** The insecure `http://` simulator URL **does not appear in any browser network log**, because the browser never calls the Rezlive XML API directly:

- **Browser → site:** `POST https://www.es-sport.ae/wp-admin/admin-ajax.php` (`action=rezlive_search_hotels`) over **HTTPS**.
- **Browser → rezlive.com:** the only rezlive.com contact from the browser is `https://images.rezlive.com/…/thumb.jpg` (hotel thumbnails) — **4 requests, all HTTPS**. No insecure browser request exists to capture.
- **Server → Rezlive (the vulnerability):** the WordPress backend calls the XML API at **`http://xmlhub.rezlive.com/simulator.php/action/`** — **plaintext HTTP** and the **simulator/sandbox** host — transmitting the API key, username and password in clear on every search/booking. This is a **server-to-server** call, evidenced by the stored WordPress option `rezlive_xml_action_base` (read via the connector), not by browser traffic.

**Credential handling.** No `api_key`/`password` appeared in any captured browser request (verified). In `rezlive-http-request.png`, `rezlive_xml_api_key` and `rezlive_password` are shown **«REDACTED»**, `rezlive_username`/`rezlive_agent_code` are masked, and the WordPress nonces in the admin-ajax body are redacted. The plaintext endpoint URL (`rezlive_xml_action_base`) is shown verbatim as it is the finding itself and is not a secret.

**Remediation:** point `rezlive_xml_action_base` at the **HTTPS production** endpoint (not the simulator), and move the Rezlive credentials out of autoloaded `wp_options` into encrypted storage / environment config.

## Raw capture data (supporting, no credentials)
- `_capture-results.json` — per-URL status/content-type for #1–#4.
- `_network-report.json` — full browser request list from the widget search, admin-ajax responses, and the (empty) list of insecure browser requests.
- `_widget-context.json` / `_widget-fill.json` — widget state (package product 6949, city 967, hotel IDs 104420/104419/153870/209552) and the fields set for the read-only search.
