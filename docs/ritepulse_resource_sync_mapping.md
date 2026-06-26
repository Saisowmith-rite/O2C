# RitePulse → O2C Resource Allocation — Field Mapping

Source: RitePulse `GET https://ritepulse-dev.rite.digital/api/revenue/multiple?filter=...&project_id=<id>&date=<yyyy-mm-dd>`
Target: `oc_resource_allocation` (written via `POST /oc/accrual/projects/:id/resources`)

Each RitePulse `resource_allocation_line_item` record maps to one O2C resource line.

## Field mapping

| O2C column (`oc_resource_allocation`) | Source | Rule |
|---|---|---|
| `employee_name` | API | `employee_name` |
| `employee_id` | API | `employee_id` |
| `org_designation` | **API** | = `role_name` *(decision)* |
| `allocation_start` | API | `allocation_start_date` |
| `allocation_end` | API | `allocation_end_date` |
| `billing_status` | API | `billing_status` — normalize (`billable`→`Billable`, `non_billable`→`Non-Billable`) |
| `resource_type` | API | `resource_type` — normalize (`employee`→`Employee`) |
| `country_id` | **Master** `oc_country` | map API `country` name → `country_id` (case-insensitive) |
| `client_role_name` | API | `client_role` (= `role_name`) |
| `role_name` | API | `role_name` |
| `corp_role_id` | **Master** `oc_corp_role_master` | match API `role_name` + `grade` → `role_id` *(by name, not API `role_id`)* |
| `client_role_id` | Master / reconcile | resolve from role master / rate card by role name |
| `grade` | API | `grade` |
| `skill` | API | `skill` |
| `corp_cost_per_hr` | **Master lookup** `oc_corp_rate_master` | see lookup below *(decision: master, not API value)* |
| `bill_rate_per_hr` | **Master lookup** — rate card | match client role to the project's approved rate-card labor line |
| `rate_currency` | Master / project | the project's rate-card currency (API `rate_card_currency` echoes it) |
| `billable_hrs_per_day` | API | `billable_hours_per_day` |
| `allocation_pct` | API | `allocation_pct` |
| `resource_number` | **O2C-generated** | system sequence on insert |
| (external ref) | API | store RitePulse `resource_id` if we add a reference column |

## Decisions (locked)
1. **`org_designation` = API `role_name`.**
2. **`corp_cost_per_hr` = master lookup** from `oc_corp_rate_master` (not the API's `corporate_cost_per_hr`).
3. **`role_id` reconciliation: match by role NAME**, ignore RitePulse `role_id` (it's their internal id; e.g. for "wajahadali shaik" `role_id` 185 coincides with the `employee_id`).

## Corp cost lookup (`corp_cost_per_hr`)
Schema: `oc_corp_role_master(role_id PK, role_name, grade)` unique `(role_name, grade)`;
`oc_corp_rate_master(role_id, country_id, currency_code, cost_per_month, cost_per_hr, effective_start_date, effective_end_date, status)`.

Steps per resource:
1. `role_id` ← `oc_corp_role_master` WHERE `UPPER(role_name)=UPPER(:role_name)` AND `UPPER(grade)=UPPER(:grade)`.
2. `country_id` ← `oc_country` WHERE `UPPER(country_name)=UPPER(:country)`.
3. `cost_per_hr` ← `oc_corp_rate_master`
   WHERE `role_id=:role_id` AND `country_id=:country_id` AND `currency_code=:rate_currency`
   AND `status='Active'` AND `SYSDATE BETWEEN effective_start_date AND NVL(effective_end_date, SYSDATE)`.
4. Fallback if no master row: leave null / use API `corporate_cost_per_hr` (decide).

> Mirrors the live-lookup pattern already used in `pkg_oc_estimation.compute_pnl`
> (see `migrations/28_cost_from_corp_rate_master.sql`), which reads
> `cost_per_month` filtered by role + country + currency + active + effective dates.

## Bill rate lookup (`bill_rate_per_hr`) — NOT in the API
Derived from the project's **approved rate card** labor line by matching the
resource's client role (and currency). This is the one business field the API
cannot supply.

## Summary
- **From RitePulse API:** employee name/id, org_designation(=role_name), allocation dates, billing status, resource type, role name, grade, skill, billable hrs/day, allocation %.
- **From O2C masters:** `country_id` (oc_country), `corp_cost_per_hr` (oc_corp_rate_master), `bill_rate_per_hr` (rate card), `rate_currency` (rate card), `resource_number` (generated).
- **Reconcile by name:** corp/client role → role master (ignore RitePulse `role_id`).

---

## "Get Resources" button — implementation

Page: `main-res-allocation-page` → button wired to `getResourcesChain`.

**Project key:** projects are matched across systems by **project code**
(`oc_project.project_number`, e.g. `PRJ-2026-1002`), identical in both. The RitePulse
call passes it as `project_code=<code>` (their `project_id` param is numeric and
returns 422 for a code); the O2C import endpoint uses the numeric PK.

Flow:
1. `GET https://ritepulse-dev.rite.digital/api/revenue/multiple?filter=resource_allocation_line_item&project_code=<projectCode>`
2. For each record → `POST /oc/accrual/projects/<projectPk>/resources/import`
   (handler resolves country_id, corp_cost_per_hr, bill_rate_per_hr from masters — see `migrations/35_resource_import_handler.sql`).
3. Reload the grid; toast "Imported N / M failed".

### CORS (current approach)
The browser calls RitePulse directly. **RitePulse must return
`Access-Control-Allow-Origin`** for the VBCS app origin
(`https://eudu-dev19fmfvwm-demoservices001-phx.developer.ocp.oraclecloud.com`).
If it does not, the browser blocks the call and the button fails with an error
toast (by design — no silent fallback).

### Server-side alternative (documented for later, not implemented)
If CORS cannot be enabled on RitePulse, move the RitePulse call server-side so the
browser never talks to RitePulse directly:

1. Create an ORDS PL/SQL handler, e.g. `POST /oc/accrual/projects/:id/resources/sync`.
2. In the handler, call RitePulse with `APEX_WEB_SERVICE.MAKE_REST_REQUEST`
   (or `UTL_HTTP`), passing `project_id=<project_number>`.
   - Requires a **network ACL** granting the ORDS schema access to
     `ritepulse-dev.rite.digital`, and an **Oracle wallet** for the HTTPS cert
     (or `APEX_WEB_SERVICE` with the cert in the APEX wallet).
3. Parse the JSON array (`JSON_TABLE`), then run the same per-row resolution +
   insert already in `35_resource_import_handler.sql` (factor it into a procedure
   both handlers share).
4. Frontend then calls only the single O2C `…/resources/sync` endpoint — no
   cross-origin request, no CORS dependency.

Trade-off: no CORS issues and one round-trip, but needs DBA setup (ACL + wallet)
and ORDS↔RitePulse network reachability.
