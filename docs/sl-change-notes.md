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

## SL 43 — Make Rate Card Lines column headings legible

**Priority:** P4-Low · **Feature:** Volume Rate Cards (rate-card detail lines grid)
**Observation:** *"Rate card Lines heading titles are very minimal and not seen at all. Though there is a tooltip, I feel this can be improved."*

### File: `webApps/vbredwoodapp/resources/css/redwood-overrides.css`
- **Reason:** The four line grids used the default Redwood `oj-table` header style — faint, low-contrast, lightweight grey — so column titles were hard to read and users depended on the hover tooltip.
- **Changes:** Appended a CSS rule scoped to the rate-card detail page (`#rcDetail .oj-table-column-header-text`) making headers dark (`#1f2937`), bold (700), 12px with slight letter-spacing, and `white-space:normal` so longer titles wrap instead of truncating. Reuses the same `.oj-table-column-header-text` hook already used by the Financial Summary (`.pnl-val-hdr`). No markup/column-definition changes.
- **Summary:** Rate Card Lines column headers are now clearly legible without relying on tooltips.

---

## SL 25 (remark) — Line-level effective dates are mandatory

**Priority:** P1-Critical (SL 25 remark) · **Feature:** Rate Card Lines
**Observation:** *"Line level dates are mandatory."* Volume line dates were fully optional; Labor/TM showed an asterisk but had no presence validation.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.html`
- **Reason:** The line-dialog Effective Start/End date inputs weren't required for Volume (no `*`, no `required`), and the End Date label only showed `*` for Labor/TM and Milestone/Capacity.
- **Changes:** Added `required="true"` to both the Start Date input (non-Milestone/Capacity) and the shared End Date input; marked the Start label `Effective Start Date *`, and simplified the End label so the Volume branch also shows `*` (`Effective End Date *`) while Milestone/Capacity keep `Target Date *`.
- **Summary:** Line date fields now show as required in the dialog.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page-chains/saveLineToLocalChain.js`
- **Reason:** The date validation only ran when dates were present; it never enforced their presence.
- **Changes:** Added presence guards for non-milestone models, before the existing end-after-start and within-header-range checks. When **both** dates are missing it shows a single combined message *"Effective Start Date and End Date are required."*; when only one is missing it shows that field's specific message. Uses the existing `fail()` + inline `lineStartDateMessages`/`lineEndDateMessages` pattern. Milestone/Capacity keep their existing Target Date required check.
- **Summary:** Line-level effective dates are now mandatory and authoritatively enforced on save.

---

## RF-sl-57 — Milestone Target Date within header range + date format in validation messages

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page-chains/saveLineToLocalChain.js` (Milestone/Capacity Target Date within header)
- **Reason:** The within-header date-range check only ran for non-milestone models, so a Milestone/Capacity **Target Date** could fall outside the Rate Card header's effective dates.
- **Changes:** Added a range guard in the `isMilestoneModel` block — Target Date (`effectiveEndDate`) must be `>= header.effectiveStartDate` and `<= header.effectiveEndDate`, else save is blocked with a boundary-specific message (mirrors the non-milestone within-header validation).
- **Summary:** Milestone/Capacity Target Dates are now constrained to the Rate Card header effective date range.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page-chains/saveLineToLocalChain.js` (date format in messages)
- **Reason:** Within-header validation messages embedded the raw ISO date (e.g. `2026-08-31`), not the app date format shown in the header/grid.
- **Changes:** Added a `fmtD()` helper that runs header dates through `$page.functions.formatDateForDisplay(date, appDateFormat)` (app date format from `$application.variables.appDateFormat`), and applied it to every header date shown in the Target Date and Line Start/End within-header messages.
- **Summary:** Validation messages now show dates in the same format as the header (e.g. `31-Aug-2026`).

---

## RF-sl-47 — Submit pre-validation: check mandatory fields before the confirmation dialog

**Feature:** Rate Card detail — Submit for Approval
**Observation:** Clicking "Submit for Approval" opened the confirmation dialog immediately; mandatory-field validation only ran afterward in `saveAndSubmitChain`, so a card could reach the confirm/submit step with empty required header fields (e.g. Effective Start/End dates).

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.js`
- **Reason:** Needed a single, reusable rule set to validate before the confirm dialog.
- **Changes:** Added `firstSubmitValidationError(hdr, lines)` returning the first blocking message (or '') — mirrors `saveAndSubmitChain` (revenue model, client, opportunity, currency, both effective dates, end-after-start, ≤3-months-past, ≥1 line, milestone sum/uniqueness).
- **Summary:** Single source of truth for submit prerequisites.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.html`
- **Reason:** Submit button opened `confirmSubmitDialog` with no pre-check.
- **Changes:** The Submit `on-oj-action` now calls `firstSubmitValidationError` first; on any error it sets `submitValidationError` and opens the existing `submitValidationDialog` ("Cannot Submit for Approval") and returns — the confirmation dialog never opens. Valid cards proceed unchanged. `saveAndSubmitChain` left as defense-in-depth. Save as Draft already validated before its confirm dialog (unchanged).
- **Summary:** Mandatory fields are now validated before the user is asked to confirm submission.

---

## RF-sl-44 — Approved rate card edit lock (end-date + add-line only)

**Feature:** Rate Card detail — editability when status = Approved
**Observation:** *Actual:* able to edit all fields of an Approved rate card. *Expected:* once Approved, only the **end/target date of existing lines** is editable and **adding new lines** is allowed; everything else is locked. (Saving an amendment re-versions into approval — existing behavior, unchanged.)
**Decisions:** save = re-enter approval as new version; existing lines **not** deletable when Approved; editable date = all models (Volume/Labor End Date, Milestone/Capacity Target Date).

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.js`
- **Reason:** Fields were locked only for `Cancelled`; Approved left everything editable.
- **Changes:** Added three readonly helpers — `hdrLocked(isEditMode, status)` (locks header for Cancelled/Approved), `lineLocked(isEditMode, status, editingLineNo)` (locks line-dialog fields for Cancelled, or Approved+existing line — new lines stay editable via `editingLineNo === null`), `lineEndLocked(isEditMode, status)` (end/target date locked only for Cancelled, editable when Approved).
- **Summary:** Centralized the Approved/Cancelled editability rules.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.html`
- **Reason:** 41 inputs + a visibility bind-if keyed editability off `status === 'Cancelled'` only; line Delete was always available.
- **Changes:** Repointed the Header-Details field `readonly` bindings (and the “Create new opportunity” visibility bind-if) to `hdrLocked` — **except Contract Number**, which stays editable when Approved (locked only when Cancelled), since it's commonly entered after approval to flow to Revenue Generation. Repointed the 31 line-dialog field `readonly` bindings to `lineLocked`; the line End/Target Date input to `lineEndLocked`. Wrapped the line **Delete** button in all four action templates with `oj-bind-if test="status !== 'Approved'"` so it disappears for Approved. Add Line, the line Save/Update button, and the save chains are unchanged (Add already enabled for Approved; amend-save already re-versions).
- **Summary:** On an Approved card, header is read-only, existing lines expose only the end/target date (no Delete), and new lines can still be added fully; Draft/Pending/Cancelled behave as before.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.html` (duplicate header labels)
- **Reason:** Each Header-Details field shows a styled uppercase `<div>` label **and** the component's own `label-hint`; in read-only (locked) mode OJ stacks the `label-hint` above the value, so the field name appeared twice (e.g. "CLIENT NAME" then "Client").
- **Changes:** Added `label-edge="none"` to all 10 header field components (Revenue Model, Client, Opportunity ×2, Currency, Contract Number, Eff Start/End, UOM, Estimated Revenue) so the component renders no label of its own (the `label-hint` remains for accessibility). The styled `<div>` is now the single visible label in both locked and editable states.
- **Summary:** Header field names display once when locked (and editable).

---

## RF-sl-33 — A Cancelled rate card is fully editable and re-submittable

**Feature:** Rate Card detail — editability/visibility when status = Cancelled
**Observation:** *Actual:* after a submitted RC is Cancelled, Add Line is hidden, lines are View-only, header is read-only, and Submit is gone. *Expected:* cancellation pulls the submission back for editing — the user can edit/add/delete lines (and header) and **submit again**. So Cancelled should behave like Draft, not a locked state.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.js`
- **Reason:** The readonly helpers locked Cancelled.
- **Changes:** `hdrLocked` and `lineLocked` now lock only for `Approved` (Cancelled removed); `lineEndLocked()` returns `false` (end/target date never locked).
- **Summary:** Cancelled is no longer treated as locked by the field helpers.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.html`
- **Reason:** ~18 gates treated `status === 'Cancelled'` as locked.
- **Changes:** Contract Number `readonly → false`; **Submit for Approval** gate drops `&& status !== 'Cancelled'`; **Add Line** wrappers (×4) → `canEdit`; line **View** wrappers (×4) → `!canEdit`; line **Edit/Delete/Copy** wrappers (×4) → `canEdit` (Delete still hidden for Approved via the RF-sl-44 inner bind-if); line-dialog **Save/Update** gate → `canEdit`; dialog footer button → always "Cancel"; the 5 slab/tier add/delete controls now gated by `!lineLocked(...)` (show for Cancelled, hide for an Approved existing line). Only the status **chip** still references `Cancelled`.
- **Summary:** A Cancelled card now allows full header/line editing, add/delete, and Submit.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page-chains/saveAndSubmitChain.js`
- **Reason:** The L1 transition (`submitRateCard`) only fired for Draft.
- **Changes:** `if (hdr.status === 'Draft' || hdr.status === 'Cancelled')` now calls `submitRateCard`; success message includes Cancelled.
- **Summary:** Submitting a Cancelled card transitions it to PendingL1.

> **Backend dependency:** re-submit calls `oc_ratecard/updateRateCard` + `submitRateCard` on a Cancelled card. If ORDS rejects a **Cancelled → PendingL1** transition, the backend must permit it; the chain's error toast/console will surface the real ORA/HTTP message. Verify on first test.

---

## RF-sl-46 — Restrict Cancel to Draft/Rejected and require a cancellation reason

**Feature:** Rate Card listing — Cancel action
**Observation:** *"Why is Cancel enabled for 'Pending Level 1 Approval'?"* Cancel was available for Draft/PendingL1/PendingL2. Once submitted for approval, a card shouldn't be cancellable by the maker (approvers Reject instead). Decision (user): Cancel only for **Draft** and **Rejected**, and clicking Cancel must capture a **reason** before proceeding.

### File: `webApps/vbredwoodapp/flows/main/pages/main-rate-cards-page.html`
- **Reason:** Cancel `oj-bind-if` allowed Draft/PendingL1/PendingL2; and the "Yes, Cancel Rate Card" button fired even with an empty reason (the required text-area wasn't enforced on the button).
- **Changes:** (1) Gating changed to `status === 'Draft' || status === 'Rejected'` (still creator-or-Admin). (2) The confirm button now trims `cancelComments`; if empty it calls the `cancelCommentsField` `validate()` (shows "required") and returns without cancelling. The reason dialog already existed; it now blocks until filled.
- **Summary:** Cancel is no longer shown for Pending cards; it appears only for Draft/Rejected and requires a cancellation reason. (`cancelRateCardChain` already required+sent `comments` server-side — now matched on the UI.)
