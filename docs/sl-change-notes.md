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
  Errors are surfaced via the existing `fail()` helper (same line-dialog error area as other tier validations). **All** offending tiers are collected into a `tierErrors` array and reported together (single combined message) instead of stopping at the first failure — so when both an ARC and an RRC tier are wrong, both messages show.
- **Summary:** Tier % Change is now validated to be a positive multiple of its ARC/RRC deadband %, blocking save otherwise, with every offending tier reported in one go.
