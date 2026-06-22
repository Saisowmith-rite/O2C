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
