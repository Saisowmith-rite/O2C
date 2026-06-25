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

---

## NW-3 — Catalogue: Item Grouping master + Unit & Grouping on Items

**Type:** New Work (feature) · **Feature:** Configuration → Catalogue (Item Grouping, Units, Items)
**Requirement:** Add a new master **Item Grouping** (seed values AMS, IMS, BPOS, Manufacturing; extensible) usable as a filter. Keep **Units** creation first (prerequisite master). When creating an **Item**, **Unit** and **Item Grouping** must be selected from LOVs defined beforehand.
**Decisions (confirmed with requester):** (1) Item Grouping is a full master (table + CRUD page), not a static code list. (2) Unit and Item Grouping are **required** on an item. (3) A **unit is exclusive to one item** — a unit already tagged cannot be selected for another item; an item grouping is shared across items. (4) A unit becomes assignable again when freed (its item is deleted, or the item's unit is cleared/changed). Existing items keep NULL unit/grouping until edited.

> Delivered in two phases: **Phase 1** = the Item Grouping master end-to-end; **Phase 2** = wiring Unit + Item Grouping into the Items master with the exclusivity rule.

### File: `scripts/core/01_master_tables.sql`  (fresh-install schema)
- **Reason:** New master table and item↔unit/grouping links were needed in the base schema.
- **Changes:** Added table **`OC_ITEM_GROUPING`** (`grouping_id` PK identity, `grouping_name` UNIQUE, `description`, `effective_date`, `status` Active/Inactive check, audit cols). Added columns **`ITEM_GROUPING_ID`** and **`UNIT_ID`** to `OC_CATALOGUE_ITEM`, plus (after both tables exist) FK `fk_oc_item_grouping` → `oc_item_grouping`, FK `fk_oc_item_unit` → `oc_catalogue_unit`, index on grouping, and **`uk_oc_item_unit UNIQUE (unit_id)`** (a unit tags at most one item; NULLs allowed so existing rows are unaffected).
- **Summary:** Base schema now includes the Item Grouping master and the exclusive item→unit / item→grouping links.

### Files: `scripts/migrations/26_item_grouping.sql`, `scripts/migrations/27_item_unit_link.sql`  (existing-DB upgrade)
- **Reason:** Running databases need the same schema/ORDS without a full reinstall.
- **Changes:** **26** — idempotent (`-955/-1430/-2275` guards + MERGE): creates `OC_ITEM_GROUPING`, adds `ITEM_GROUPING_ID`+FK to items, AutoREST-enables the table, defines the `oc.masters` item-grouping handlers + `in-use-item-groupings`, the `oc.lov active-item-groupings` handler, and seeds AMS/IMS/BPOS/Manufacturing. **27** — adds `UNIT_ID`+FK+`UNIQUE` to items, redefines `oc.masters catalogue-items` POST/PUT to persist `unitId`+`itemGroupingId`, and defines `oc.lov assignable-units`.
- **Summary:** Two re-runnable migrations bring existing environments to the new schema + endpoints.

### File: `scripts/core/07_seed.sql`
- **Reason:** Default groupings expected on first load.
- **Changes:** MERGE-seeds AMS, IMS, BPOS, Manufacturing into `oc_item_grouping`; added `item_groupings` to the seed-summary count.
- **Summary:** Item Grouping master ships with the four standard values.

### File: `scripts/install_all.sql`
- **Reason:** The full-install summary banner enumerates the core tables; the new master should be listed.
- **Changes:** Added `OC_ITEM_GROUPING` to the "Core tables" PROMPT summary line (next to `OC_CATALOGUE_ITEM`/`OC_CATALOGUE_UNIT`). The installer runs the core scripts that already create the table — no run-order change needed; migrations 26/27 are applied separately for existing DBs.
- **Summary:** Fresh-install summary reflects the Item Grouping table.

### File: `scripts/core/ords/01_ords_enable.sql`
- **Reason:** The list GET for groupings uses AutoREST.
- **Changes:** AutoREST-enabled `OC_ITEM_GROUPING` as alias `oc_item_groupings`.
- **Summary:** `GET /oc_item_groupings/` is available for the list page.

### File: `scripts/core/ords/02_ords_lov.sql`
- **Reason:** Dropdowns need active-row LOVs; the Unit dropdown must enforce exclusivity.
- **Changes:** Added `active-item-groupings` (active groupings) and **`assignable-units`** — active units NOT tagged to another item, with an optional `:item_id` bind so an item's own current unit stays selectable on edit. Header endpoint list updated.
- **Summary:** LOVs exist for the grouping dropdown and for exclusivity-aware unit selection.

### File: `scripts/core/ords/03_ords_masters.sql`
- **Reason:** CRUD for the new master; items must persist the two new FKs.
- **Changes:** Added `item-groupings` POST / PUT / **guarded DELETE** (409 when referenced by items) + `in-use-item-groupings` GET. Extended `catalogue-items` POST to insert `item_grouping_id`+`unit_id`, and PUT to update them using `JSON_EXISTS` guards (so the status-only toggle PATCH doesn't null them out).
- **Summary:** Full server-side CRUD for groupings and item↔unit/grouping persistence.

### Files: `services/oc_masters/service.json` + `services/oc_masters/openapi3.json`
- **Reason:** VB only exposes operations/fields declared in the service definition.
- **Changes:** Registered `getItemGroupings`, `createItemGrouping`, `patchItemGrouping`, `deleteItemGrouping`, `getInUseItemGroupingIds`; added `OcItemGrouping{Item,Collection,Payload}` schemas; extended `OcCatalogueItemItem` (`item_grouping_id`,`unit_id`) and `OcCatalogueItemPayload` (`itemGroupingId`,`unitId`).
- **Summary:** Masters service exposes grouping CRUD and the extended item payload.

### Files: `services/oc_lov/service.json` + `services/oc_lov/openapi3.json`
- **Reason:** The Unit dropdown calls the exclusivity LOV with an item context.
- **Changes:** Registered `lovAssignableUnits` (`/oc/lov/assignable-units`) with an optional `item_id` query param.
- **Summary:** Front end can fetch assignable units (optionally excluding the edited item's own unit from the taken set).

### New page: `main-item-grouping-page` (`.json` / `.html` / `.js` + `main-item-grouping-page-chains/`)
- **Reason:** Item Grouping is a full master and needs its own managed page.
- **Changes:** Cloned the Units master page set, renamed to grouping (`grouping_id`/`grouping_name`): list with smart-search filters (Grouping Name / In Use / Status / Effective Date), Add/Edit dialog, status toggle, delete-with-confirm, audit logging as entity type **"Item Grouping"**. Ten chains: `loadItemGroupingPageData`, `fetchItemGroupings`, `buildItemGroupingSmartFilterOptions`, `openAddItemGroupingDialog`, `closeAddItemGroupingDialog`, `openEditItemGrouping`, `saveItemGrouping`, `deleteItemGrouping`, `toggleItemGroupingStatus`, `navAudit`. New `resources/search-config/itemGroupingSearchConfig.json`.
- **Summary:** A complete Item Grouping master page consistent with Units/Items.

### Files: `webApps/.../pages/shell-page.html` + `shell-page-chains/catalogueSubChangedChain.js`
- **Reason:** The new master needs a navigation entry under Catalogue.
- **Changes:** Added an **"Item Grouping"** sub-item under Configuration → Catalogue (after Units), keyed off `catalogueSubPage === 'itemGrouping'`; `catalogueSubChangedChain` now maps `units→main-units`, `items→main-items`, `itemGrouping→main-item-grouping`.
- **Summary:** Item Grouping is reachable from the Catalogue nav group.

### File: `webApps/.../flows/main/pages/main-items-page.json`
- **Reason:** The Items page needs the two new fields, dropdown data, display maps, and the grouping filter.
- **Changes:** Extended `itemType` (`item_grouping_id`,`grouping_name`,`unit_id`,`unit_name`) and `newItemRecord`; added `unitsLovADP`/`groupingsLovADP` (dropdowns), `unitsMap`/`groupingsMap` (id→name for list display), `groupingNameOptionsADP` + `ItemGroupingFilter` in the search context, and `unitLovType`/`groupingLovType` types. Replaced the auto-fire `pendingEditItemId` trigger with an `editItemTrigger` counter so re-editing the same row reliably re-opens.
- **Summary:** Items page state supports unit/grouping selection, display, and filtering.

### File: `webApps/.../flows/main/pages/main-items-page.html`
- **Reason:** Render the selections, show the new columns, and load assignable units on edit.
- **Changes:** Added required **Item Grouping** and **Unit** `oj-select-single` dropdowns to the Add/Edit dialog; added **Item Grouping** and **Unit** columns to the table; the Edit button now sets `pendingEditItemId` and bumps `editItemTrigger` (routing through `openEditItemChain`) instead of inlining record setup.
- **Summary:** The Items dialog captures Unit + Item Grouping and the list shows them.

### Files: Items chains (`main-items-page-chains/`)
- **Reason:** Load LOVs + display maps, enforce the new required fields, persist the ids, and keep unit exclusivity correct per dialog.
- **Changes:** `loadItemsPageDataChain` now loads all units→`unitsMap`, all groupings→`groupingsMap` + active dropdown options, primes assignable units (Add), then loads items. New **`fetchAssignableUnitsChain`** calls `oc_lov/lovAssignableUnits` (passing `item_id` when editing) → `unitsLovADP`. `fetchItemsChain` enriches each row with `grouping_name`/`unit_name` from the maps. `openAddItemDialogChain` resets the record and refreshes assignable units; `openEditItemChain` sets `item_grouping_id`/`unit_id` and fetches assignable units for that item. `saveItemChain` validates Item Grouping + Unit as required and sends `itemGroupingId`+`unitId`. `buildItemsSmartFilterOptionsChain` builds Item Grouping filter options. New `resources/search-config/itemSearchConfig.json` `ItemGroupingFilter` (field `grouping_name`).
- **Summary:** Items now require and persist Unit + Item Grouping, display their names, filter by grouping, and never offer a unit already tagged to another item (freed units reappear when their item is deleted or its unit changed).

### Phase 3 — Rate Card "Add Line": auto-fill Unit from the selected Item
**Decision (requester):** On the Rate Card line dialog (Volume), selecting an Item should auto-populate its linked Unit, and the Unit field is **read-only/derived** (each item has exactly one tagged unit).

#### File: `scripts/core/ords/02_ords_lov.sql` + `scripts/migrations/28_active_items_unit_lov.sql`
- **Reason:** The `active-items` LOV (used by the RC line Item dropdown) returned only `item_id`/`item_name`/`description`, so the page had no way to know an item's unit.
- **Changes:** Redefined `oc.lov active-items` to LEFT JOIN `oc_catalogue_unit` and also return `unit_id` + `unit_name`. Migration **28** redefines the handler on existing DBs (idempotent).
- **Summary:** Active-items LOV now carries each item's tagged unit.

#### Fix: restore `oc.lov/opportunities` (was 404 after re-running core LOV script)
- **Reason:** The `opportunities` LOV handler existed only in migrations (`05b`/`09`), never in `core/ords/02_ords_lov.sql`. Because `core/02` begins with `ORDS.DELETE_MODULE('oc.lov')` and rebuilds the module from its own contents, re-running it (e.g. to pick up `assignable-units`/`active-item-groupings`) **dropped** `opportunities` → `GET /oc/lov/opportunities` returned 404.
- **Changes:** Added the `opportunities` template + handler (with the `09` `JOIN oc_customer` fix) into `core/ords/02_ords_lov.sql` so the core module is complete, and folded the same idempotent restore into migration **28** so a single run leaves `oc.lov` whole.
- **Summary:** `oc.lov` is now self-complete in the core script; re-running migration 28 restores `opportunities`.

#### Files: `services/oc_lov/service.json` + `services/oc_lov/openapi3.json`
- **Reason:** Surface the new fields in the service contract.
- **Changes:** Added `unit_id` + `unit_name` to `LovCatalogueItemItem`.
- **Summary:** LOV item schema exposes the unit.

#### File: `webApps/vbredwoodapp/flows/main/pages/main-rc-detail-page.html`
- **Reason:** Item and Unit were independent dropdowns; the unit had to be picked manually.
- **Changes:** The Volume **Item** select's `on-oj-value-action` now looks up the chosen item in `itemsADP` and sets `currentLine.unitId`/`unitName` from its tagged unit (adding it to `unitsADP` if absent). The **Unit** select is now `readonly="true"` (derived) with placeholder "Auto-filled from Item". Labor/T&M (role + header UOM) is unaffected (guarded by `revenueModel === 'Volume'`).
- **Summary:** Picking an Item auto-fills its Unit, and Unit is no longer manually editable on the line.

> **Caveat:** if a selected item has **no** unit tagged in the Items master, the (read-only) Unit stays empty and the line's "Unit required" validation will block save — tag the unit on the item in Catalogue → Items first. **Deploy note:** requires migration **28** on the target ORDS schema (`o2c_uat`).
