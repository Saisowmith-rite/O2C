# O2C Module Feedback — Change Notes

Running log of code changes made while resolving the "Module Feedback" observations
(`O2C Test Observations As of 20_June.xlsx`). One section per SL item. Each file entry
records **Reason**, **Changes**, and **Summary**.

---

## SL 14 — ARC/RRC unit-rate-change % must be increments of the deadband %

**Priority:** P1-Critical · **Feature:** Customer / Volume Rate Cards
**Observation:** *ARC unit rate change % must always be increments of the upside deadband %; RRC unit rate change % must always be increments of the downside deadband %.* Validation was missing.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page-chains/saveLineToLocalChain.js`
- **Reason:** The deadband validation block checked `upsidePct`/`downsidePct > 0` and "at least one tier" but never enforced that each tier's `unitRateChangePct` is a whole multiple of the relevant deadband %. An ARC tier of 7% was wrongly accepted under a 5% upside deadband.
- **Changes:** Added a loop (inside the existing `deadbandApplicable === 'Yes'` block, after the "at least one tier" guard) that, for `Tier Based` / `Tier Range Based`, iterates `$page.variables.currentTiers`:
  - step = `upsidePct` for `direction === 'ARC'`, else `downsidePct`;
  - rejects a missing/`<= 0` % Change;
  - rejects when the deadband step isn't set;
  - rejects when `unitRateChangePct` is not a positive integer multiple of step (float-tolerant):
    ```js
    var ratio = pct / step;
    var nearest = Math.round(ratio);
    if (nearest < 1 || Math.abs(ratio - nearest) > 1e-6) { fail(...); return; }
    ```
  Errors are surfaced via the existing `fail()` helper (same line-dialog error area as other tier validations). **All** offending tiers are collected into a `tierErrors` array and reported together instead of stopping at the first failure — so when both an ARC and an RRC tier are wrong, both messages show. Messages are joined with `\n` (one per line).
- **Summary:** Tier % Change is now validated to be a positive multiple of its ARC/RRC deadband %, blocking save otherwise, with every offending tier reported (one per line).

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.html`
- **Reason:** The line-dialog validation banner rendered `lineDialogError` in a plain `<span>`, so multi-line (multi-tier) messages collapsed onto one line.
- **Changes:** Banner message span now uses `white-space:pre-line;` to honor `\n` line breaks, and the banner container aligns `flex-start` so the warning icon stays top-aligned with multi-line text (line ~822-824).
- **Summary:** Multiple validation messages now display one per line in the line dialog.

---

## SL 18 — Show the exact values set up in the Group/Customer success message

**Priority:** P2-High · **Feature:** Country / Customer
**Observation:** The generic "Group/Customer created successfully" toast didn't show what was set up, so users couldn't follow their data definitions when moving to the next configuration page.

> **Active vs legacy pages:** the running app routes the **standalone** pages
> `main-customer-groups-page` and `main-customer-list-page` (confirmed from the live
> console: page `main-customer-groups`, endpoint `oc/masters/customer-groups`). The
> combined `main-customer-page` is legacy/unused (not routed in any flow), so SL 18
> was applied to the standalone chains; the legacy chains were left untouched.

### File: `webApps/vbredwoodapp/flows/main/pages/main-customer-list-page-chains/saveCustomerChain.js`
- **Reason:** Success toast was generic ("Customer created successfully.") and disappeared (transient), hiding the saved values.
- **Changes:** Replaced with a vocabulary-enriched sentence including the customer **name and code**, the **group**, and (when set) the **effective date** formatted via `$page.functions.formatDateForDisplay(effectiveDate, appDateFormat)` (guarded if the helper is absent). Reuses in-scope `customerName`, `customerCode`, `grpName`, `effectiveDate`. `displayMode` changed `transient` → `persist`. Example: *Customer "Tata Motors" (Code: TATA) has been created successfully under group "Automotive", effective 01-Jul-2026.*
- **Summary:** Customer save confirmation now states the exact values and stays on screen until dismissed.

### File: `webApps/vbredwoodapp/flows/main/pages/main-customer-groups-page-chains/saveCustomerGroupChain.js`
- **Reason:** Same generic/transient toast for groups.
- **Changes:** Enriched message naming the group, `displayMode` `transient` → `persist`. Example: *Customer group "Automotive" has been created successfully.*
- **Summary:** Group save confirmation now names the group and persists.

---

## Stale master lists after delete/create — cache-busting (Customer module)

**Feature:** Customer Groups / Customers (live pages `main-customer-groups-page`, `main-customer-list-page`)
**Symptom:** Deleting a group showed "deleted" but the group reappeared after refresh; same for the customers list. Diagnosis: the delete/create succeed server-side, but the refresh GET (`oc_masters/getCustomerGroups` / `getCustomers` → ORDS `GET /oc_customer_groups/`, `/oc_customers/`) was served from the browser / VBCS offline-persistence cache.

### Files: `services/oc_masters/service.json` and `services/oc_masters/openapi3.json`
- **Reason:** VB only serializes query params declared in the OpenAPI; a cache-buster param must be declared before it can be passed.
- **Changes:** Added an optional `nocache` (string, query) parameter to `getCustomerGroups` and `getCustomers` in both files. ORDS auto-REST ignores the unknown param, so results are unchanged.
- **Summary:** The two list GETs can now accept a cache-buster.

### Files: `main-customer-groups-page-chains/fetchCustomerGroupsChain.js`, `main-customer-list-page-chains/fetchCustomersChain.js`
- **Reason:** Refresh re-used the same cached URL.
- **Changes:** Pass `uriParams: { nocache: Date.now() }` on the list `callRest`, making each fetch a unique URL that bypasses the browser/offline cache.
- **Summary:** Group/customer lists now always reflect the latest server state after create/delete/update, including after a page refresh.

> **Backend follow-up (not in this repo):** POSTs to `…/oc/masters/customer-audit` are **CORS-blocked** (no `Access-Control-Allow-Origin` for the `developer.ocp.oraclecloud.com` origin), so audit-log writes silently fail (caught, non-blocking). ORDS CORS allowlist for the `customer-audit` resource needs the preview origin added.
>
> The same `nocache` one-liner can be applied to the other master lists (countries, items, units, currencies) if they show the same staleness.

---

## SL 29 — Freeze identity + Actions columns in the rate-card lines grid

**Priority:** P3-Medium · **Feature:** Volume Rate Cards (rate-card detail lines grid)
**Observation:** *"Freeze the left columns while scrolling for actions; alternatively move Action and Status to prior columns."* On wide line tables the row identity scrolled out of view and Actions sat at the far right.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.html`
- **Reason:** On a wide line table the **Actions** column (Edit/Delete/Copy) scrolled out of reach. (There is no per-line "Status" column, so the "move Action/Status" alternative didn't apply.)
- **Changes:** In each of the four line tables' `columns` JSON, added `"frozenEdge":"end"` to the **Actions** column only, reusing the `frozenEdge` mechanism already on the rate-card listing. The identity column (`Item / Service` / `Client Role` / `Milestone Name`) is intentionally left **width-less/elastic** so the grid still stretches to fill the container — frozen columns require a fixed width, which would otherwise leave blank space on wide screens.
  - **Decision (user):** "Pin Actions only, keep stretch" — an earlier iteration also froze the identity column to the start (with fixed widths) but that stopped the table stretching and left a right-side gap on wide screens, so the start-freeze + fixed widths were reverted.
- **Summary:** Actions stays pinned to the right while the other columns scroll, and the grid still auto-fills the width. Visible only when the grid overflows horizontally (narrow window / Labor-T&M card).

### File: `webApps/vbredwoodapp/flows/main/pages/main-rate-cards-page.html`
- **Reason:** On the **rate-card listing**, the left columns were already frozen (`RC Number/Version/Client/Revenue Model`) but **Actions** had no freeze, so the action icons (Submit/Cancel/Copy/Approve) scrolled off the right edge and were clipped — the real-world manifestation of SL 29 on the listing.
- **Changes:** Added `"frozenEdge":"end"` to the listing's `Actions` column so it stays pinned on the right and the action buttons are always reachable.
- **Summary:** Listing Actions column is now always visible (pinned right); left identity columns remain pinned left.
