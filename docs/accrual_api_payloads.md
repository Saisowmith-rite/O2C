# O2C — POST/PUT Payload Reference

Base URL: `https://ords-sit.rite.digital/ords/o2c_uat`

All write endpoints accept `application/json`. Field names below are the **exact
JSON keys** the ORDS handlers read (ORDS auto-binds top-level JSON keys to the
PL/SQL `:bindVariable` of the same name). Path parameters (`:id`, etc.) come from
the URL, **not** the body. Dates are strings in **`YYYY-MM-DD`** format.

Source of truth: `scripts/accrual/07_accrual_ords.sql` (accrual module) and
`scripts/migrations/32_opportunity_code.sql` (opportunity master).

---

## Projects — `main-proj-master-page`

### POST `/oc/accrual/projects` — create
`project_number` is auto-generated server-side (`PRJ-YYYY-NNNN`); do **not** send it.

```json
{
  "projectName": "Acme Migration",
  "customerId": 22,
  "opportunityId": 59,
  "orderId": null,
  "contractId": "CTR-2026-004",
  "rateCardId": 64,
  "revenueModel": "T&M",
  "currencyCode": "USD",
  "projectStartDate": "2026-06-25",
  "projectEndDate": "2026-12-31",
  "status": "Active",
  "createdBy": "user@rite.digital"
}
```
| Field | Type | Required | Notes |
|---|---|---|---|
| projectName | string | ✅ | |
| customerId | number | ✅ | FK `oc_customer` |
| opportunityId | number | optional | FK `oc_opportunities_master` |
| orderId | string | optional | |
| contractId | string | ✅ (UI) | |
| rateCardId | number | optional | FK `oc_rate_card` |
| revenueModel | string | optional | `Volume`,`Labor`,`T&M`,`Labor / T&M`,`Capacity`,`Milestone` |
| currencyCode | string | optional | FK `oc_currency` |
| projectStartDate | string `YYYY-MM-DD` | ✅ (UI) | |
| projectEndDate | string `YYYY-MM-DD` | ✅ (UI) | must be ≥ start |
| status | string | optional | default `Active` |
| createdBy | string | optional | default `SYSTEM` |

**Response 201:** `{ "projectId": <number> }`

### PUT `/oc/accrual/projects/:id` — update
`:id` = numeric `project_id`. All body fields optional (NVL — only sent fields change).
```json
{
  "projectName": "Acme Migration v2",
  "customerId": 22,
  "opportunityId": 59,
  "orderId": "ORD-12",
  "contractId": "CTR-2026-004",
  "rateCardId": 64,
  "revenueModel": "T&M",
  "currencyCode": "USD",
  "projectStartDate": "2026-06-25",
  "projectEndDate": "2026-12-31",
  "status": "Active",
  "updatedBy": "user@rite.digital"
}
```
**Response 200:** `{ "projectId": <id> }`

---

## Resource Allocation — `main-res-allocation-page`

### POST `/oc/accrual/projects/:id/resources` — add (projectId from URL)
### POST `/oc/accrual/resources` — add (projectId in body)
Same body; the standalone variant additionally **requires `projectId`**.
```json
{
  "projectId": 22,
  "employeeName": "Jane Doe",
  "employeeId": "E1024",
  "orgDesignation": "Senior Consultant",
  "corpRoleId": 7,
  "roleName": "Consultant",
  "allocationStart": "2026-07-01",
  "allocationEnd": "2026-12-31",
  "billingStatus": "Billable",
  "resourceType": "FTE",
  "countryId": 1,
  "clientRoleId": 3,
  "clientRoleName": "Developer",
  "grade": "B2",
  "skill": "Java",
  "corpCostPerHr": 18.5,
  "billRatePerHr": 45.0,
  "rateCurrency": "USD",
  "billableHrsPerDay": 8,
  "allocationPct": 100,
  "createdBy": "user@rite.digital"
}
```
| Field | Type | Required | Notes |
|---|---|---|---|
| projectId | number | ✅ for `/resources`; from URL for `/projects/:id/resources` | |
| employeeName / employeeId | string | optional | |
| orgDesignation / roleName / clientRoleName / grade / skill | string | optional | |
| corpRoleId / countryId / clientRoleId | number | optional | |
| allocationStart / allocationEnd | string `YYYY-MM-DD` | optional | |
| billingStatus / resourceType / rateCurrency | string | optional | |
| corpCostPerHr / billRatePerHr | number | optional | |
| billableHrsPerDay | number | optional | default `8` |
| allocationPct | number | optional | default `100` |
| createdBy | string | optional | default `SYSTEM` |

**Response 201:** `{ "allocationId": <number> }`

### PUT `/oc/accrual/resources/:id` — update
`:id` = `allocation_id`. All optional (NVL); add `status` and `updatedBy`.
```json
{
  "employeeName": "Jane Doe",
  "billRatePerHr": 48.0,
  "allocationPct": 80,
  "status": "Active",
  "updatedBy": "user@rite.digital"
}
```
**Response 200:** `{ "allocationId": <id> }`

---

## Client Calendar — `main-client-calendar-page`

### POST `/oc/accrual/calendar` — upsert one day
Keyed by (`customerId`, `countryId`, `calDate`) — MERGE (insert or update).
```json
{
  "customerId": 22,
  "countryId": 1,
  "calDate": "2026-07-04",
  "isWorkday": "N",
  "description": "Independence Day",
  "opportunityId": 59,
  "createdBy": "user@rite.digital",
  "updatedBy": "user@rite.digital"
}
```
| Field | Type | Required | Notes |
|---|---|---|---|
| customerId | number | ✅ | |
| countryId | number | ✅ | |
| calDate | string `YYYY-MM-DD` | ✅ | |
| isWorkday | string | optional | `'Y'` / `'N'`, default `'Y'` |
| description | string | optional | |
| opportunityId | number | optional | |
| createdBy / updatedBy | string | optional | default `SYSTEM` |

**Response 200:** `{ "status": "ok" }`

---

## Timesheet — `main-accrual-timesheet-page`

### POST `/oc/accrual/timesheet` — create monthly header
```json
{
  "projectId": 22,
  "allocationId": 14,
  "employeeId": "E1024",
  "employeeName": "Jane Doe",
  "billingStatus": "Billable",
  "periodYear": 2026,
  "periodMonth": 7,
  "workingDays": 22,
  "capType": "Monthly",
  "capHours": 176,
  "leaveHours": 0,
  "billableHours": 160,
  "nonBillableHours": 16,
  "clientRole": "Developer",
  "billRatePerHr": 45.0,
  "createdBy": "user@rite.digital"
}
```
| Field | Type | Required | Notes |
|---|---|---|---|
| projectId / allocationId | number | optional | |
| employeeId / employeeName / billingStatus / capType / clientRole | string | optional | |
| periodYear / periodMonth / workingDays / capHours | number | optional | |
| leaveHours / billableHours / nonBillableHours | number | optional | default `0` |
| billRatePerHr | number | optional | |
| createdBy | string | optional | default `SYSTEM`; status defaults `Draft` |

**Response 201:** `{ "tsHeaderId": <number> }`

### PUT `/oc/accrual/timesheet/header/:id` — update header
`:id` = `ts_header_id`. All optional (NVL).
```json
{
  "workingDays": 22,
  "capType": "Monthly",
  "capHours": 176,
  "leaveHours": 8,
  "billableHours": 152,
  "nonBillableHours": 16,
  "billRatePerHr": 45.0,
  "status": "Submitted",
  "updatedBy": "user@rite.digital"
}
```
**Response 200:** `{ "tsHeaderId": <id> }`

### POST `/oc/accrual/timesheet/lines/:headerId` — create daily line
`:headerId` = `ts_header_id`. Header totals auto-roll-up via trigger.
```json
{
  "entryDate": "2026-07-04",
  "billableHours": 8,
  "nonBillableHours": 0,
  "isLeave": "N",
  "remarks": "On-site",
  "createdBy": "user@rite.digital"
}
```
| Field | Type | Required | Notes |
|---|---|---|---|
| entryDate | string `YYYY-MM-DD` | ✅ | |
| billableHours / nonBillableHours | number | optional | default `0` |
| isLeave | string | optional | `'Y'`/`'N'`, default `'N'` |
| remarks | string | optional | |
| createdBy | string | optional | default `SYSTEM` |

**Response 201:** `{ "tsLineId": <number> }`

### PUT `/oc/accrual/timesheet/lines/:lineId/update` — update daily line
`:lineId` = `ts_line_id`. (URL has the `/update` suffix to avoid a routing conflict.)
```json
{
  "billableHours": 7,
  "nonBillableHours": 1,
  "isLeave": "N",
  "remarks": "Adjusted",
  "updatedBy": "user@rite.digital"
}
```
**Response 200:** `{ "tsLineId": <id> }`

---

## Accruals — `main-accrual-list-page` + `main-accrual-detail-page`

### POST `/oc/accrual/accruals` — create header for project + month
Customer/contract/model/currency are copied from the project header automatically.
```json
{
  "projectId": 22,
  "periodYear": 2026,
  "periodMonth": 7,
  "createdBy": "user@rite.digital"
}
```
| Field | Type | Required | Notes |
|---|---|---|---|
| projectId | number | ✅ | must exist in `v_oc_project_header` |
| periodYear / periodMonth | number | ✅ | |
| createdBy | string | optional | default `SYSTEM`; status `Draft` |

**Response 201:** `{ "accrualId": <number> }`

### PUT `/oc/accrual/accruals/:id` — save draft header
`:id` = `accrual_id`. Only updates while status = `Draft`. All optional (NVL).
```json
{
  "revenueSource": "Timesheet",
  "totalCalcRevenue": 7200.00,
  "totalMilestoneRevenue": 0,
  "totalResources": 3,
  "updatedBy": "user@rite.digital"
}
```
**Response 200:** `{ "accrualId": <id> }`

### POST `/oc/accrual/accruals/:id/confirm` — confirm (Draft → Confirmed)
Recomputes line revenue and locks the accrual.
```json
{
  "confirmedBy": "user@rite.digital"
}
```
**Response 200:** `{ "accrualId": <id>, "totalCalcRevenue": <number>, "status": "Confirmed" }`

### PUT `/oc/accrual/accruals/:id/btg` — upsert Balance-to-Go + PM confirmation
`:id` = `accrual_id`. MERGE (insert or update).
```json
{
  "totalEffortHrs": 480,
  "effortToGoHrs": 120,
  "pmConfirmationNote": "On track",
  "confirmedBy": "pm@rite.digital"
}
```
> `confirmed_on` is stamped only when `confirmedBy` is provided.

**Response 200:** `{ "accrualId": <id> }`

---

## Opportunity Master — `main-opportunity-master-page` (`oc.masters`)

### POST `/oc/masters/opportunities` — create
`opportunity_code` (`OPP-YYYY-MM-DD-NNNNN`) is auto-generated; do **not** send it.
```json
{
  "opportunityName": "US Army Corps of Engineers",
  "clientId": 22,
  "status": "Open",
  "createdBy": "user@rite.digital"
}
```
| Field | Type | Required | Notes |
|---|---|---|---|
| opportunityName | string | ✅ | unique |
| clientId | number | ✅ | FK `oc_customer` |
| status | string | optional | `Open`/`Won`/`Lost`, default `Open` |
| createdBy | string | optional | default `SYSTEM` |

**Response 201:** `{ "opportunityId": <number> }`

### PUT `/oc/masters/opportunities/:opportunity_id` — update
`:opportunity_id` = numeric `opportunity_id`. All optional (NVL).
```json
{
  "opportunityName": "US Army Corps of Engineers",
  "clientId": 22,
  "status": "Won",
  "updatedBy": "user@rite.digital"
}
```
**Response 200:** `{ "opportunityId": <id> }`

---

### Common error responses
| Status | Body | When |
|---|---|---|
| 400 | `{ "error": "<ORA message>" }` | bad input / DB error |
| 404 | `{ "error": "... not found" }` | PUT/DELETE on missing id |
| 409 | `{ "error": "..." }` | duplicate, or delete blocked by FK references |

---

# GET endpoints — responses

All GET endpoints are ORDS **collection feeds**: the response is wrapped as
```json
{ "items": [ { ...row... } ], "hasMore": false, "count": <n>, "limit": 0, "offset": 0, "links": [ ... ] }
```
The tables below list the fields of each **item**. Path params (`:id`, etc.) come
from the URL; dates are returned as `YYYY-MM-DD` strings (timestamps as ISO‑8601).

## Projects
### GET `/oc/accrual/projects` — list active projects (`V_OC_PROJECT_HEADER`, `status='Active'`)
Item fields: `project_id`, `project_number`, `project_name`, `customer_id`, `customer_name`,
`opportunity_id`, `opportunity_name`, `order_id`, `contract_id`, `revenue_model`,
`currency_code`, `project_start_date`, `project_end_date`, `rate_card_id`,
`rate_card_number`, `status`

## Resource Allocation
### GET `/oc/accrual/projects/:id/resources` — resource lines for a project (`V_OC_RESOURCE_ALLOCATION`)
`:id` = `project_id`. Item fields: `allocation_id`, `resource_number`, `project_id`,
`employee_name`, `employee_id`, `org_designation`, `allocation_start`, `allocation_end`,
`billing_status`, `resource_type`, `country_id`, `country_name`, `client_role_id`,
`client_role_name`, `grade`, `skill`, `corp_cost_per_hr`, `bill_rate_per_hr`,
`rate_currency`, `billable_hrs_per_day`, `allocation_pct`, `status`

## Client Calendar
### GET `/oc/accrual/calendar/:customerId/:countryId/:year/:month` — calendar days
Path params: `customerId`, `countryId`, `year`, `month`. Item fields: `calendar_id`,
`customer_id`, `opportunity_id`, `country_id`, `cal_month`, `cal_year`, `cal_date`,
`day_of_week`, `is_workday`, `description`

## Timesheet
### GET `/oc/accrual/timesheet/:projectId/:year/:month` — monthly headers per resource
Path params: `projectId`, `year`, `month`. Item fields: `ts_header_id`, `project_id`,
`allocation_id`, `employee_id`, `employee_name`, `billing_status`, `period_year`,
`period_month`, `working_days`, `cap_type`, `cap_hours`, `leave_hours`, `billable_hours`,
`non_billable_hours`, `total_hours`, `client_role`, `bill_rate_per_hr`, `revenue`, `status`

### GET `/oc/accrual/timesheet/lines/:headerId` — daily lines for a header
`:headerId` = `ts_header_id`. Item fields: `ts_line_id`, `ts_header_id`, `entry_date`,
`billable_hours`, `non_billable_hours`, `is_leave`, `remarks`

## Accruals
### GET `/oc/accrual/accruals` — accrual list (`V_OC_ACCRUAL_LIST`)
Item fields: `accrual_id`, `project_number`, `project_name`, `customer_name`,
`opportunity_name`, `revenue_model`, `contract_number`, `currency_code`, `status`,
`period_label`, `period_year`, `period_month`, `total_calc_revenue`, `total_milestone_revenue`

### GET `/oc/accrual/accruals/:id` — accrual header detail
`:id` = `accrual_id`. Item fields: `accrual_id`, `project_id`, `project_number`,
`project_name`, `customer_name`, `opportunity_name`, `contract_number`, `period_year`,
`period_month`, `period_label`, `revenue_model`, `currency_code`, `revenue_source`,
`total_calc_revenue`, `total_milestone_revenue`, `total_resources`, `status`,
`confirmed_by`, `confirmed_on`

### GET `/oc/accrual/accruals/:id/lines` — per-resource lines (`V_OC_ACCRUAL_DETAIL`)
`:id` = `accrual_id`. Item fields: `accrual_line_id`, `accrual_id`, `allocation_id`,
`employee_id`, `employee_name`, `billing_status`, `cap_type`, `cap_hours`, `total_ts_hours`,
`billable_hours`, `non_billable_hours`, `client_role`, `country`, `bill_rate_per_hr`,
`calculated_revenue`, `volume_tier`, `effective_rate`, `volume_revenue`, `pq_revenue`

### GET `/oc/accrual/accruals/:id/milestones` — milestone snapshot
`:id` = `accrual_id`. Item fields: `snap_id`, `accrual_id`, `milestone_id`,
`milestone_name`, `due_date`, `amount`, `is_billed`

### GET `/oc/accrual/accruals/:id/btg` — Balance-to-Go
`:id` = `accrual_id`. Item fields: `btg_id`, `accrual_id`, `total_effort_hrs`,
`effort_to_go_hrs`, `pm_confirmation_note`, `confirmed_by`, `confirmed_on`

## LOV / Masters
### GET `/oc/lov/opportunities` — opportunities for dropdowns
Optional query param: `customer_id` (filter to one client). Item fields:
`opportunity_id`, `opportunity_code`, `opportunity_name`, `client_id`, `client_name`,
`status`. Excludes `Cancelled`/`Lost`.

### GET `/oc/masters/opportunities` — opportunity master list
Item fields: `opportunity_id`, `opportunity_code`, `opportunity_name`, `client_id`,
`status`, `rate_card_id`, `created_by`, `created_on`, `updated_by`, `updated_on`.
(`client_name` is resolved client-side in the UI from the customer LOV.)
