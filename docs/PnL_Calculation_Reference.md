# O2C Revenue Estimation — P&L Calculation Reference

**Estimation ID used for examples:** 18 (USD, 1 × Project Manager, Jun 2026 – Jun 2027)

---

## 1. Database Tables Involved

| Table | Purpose |
|---|---|
| `OC_ESTIMATION` | Header — currency, dates, transition end date |
| `OC_EST_RLS_LINE` | Resource lines — rates, hours, allocation, dates |
| `OC_EST_GENERAL_INPUT` | % rates per year index (travel, contingency, etc.) |
| `OC_EST_OTHER_COST` | Other cost line definitions (labor / non-labor) |
| `OC_EST_OTHER_COST_MONTHLY` | Monthly amounts for each other cost line |
| `OC_EST_PNL_MONTHLY` | Computed P&L output — one row per month |

---

## 2. Year Index

Every month is classified into a **Year Index** (0 = Transition, 1–7 = Steady State).
This determines which row of `OC_EST_GENERAL_INPUT` applies.

### Formula

```
tYM = transition_end_year × 12 + (transition_end_month − 1)
pYM = period_year        × 12 + (period_month        − 1)

if pYM <= tYM  → year_index = 0  (Transition)
else           → year_index = CEIL((pYM − tYM) / 12)  clamped to [1, 7]
```

### Example (Estimation 18)

```
transition_end_date = 31-Aug-2026
tYM = 2026 × 12 + (8 − 1) = 24,312 + 7 = 24,319

Jun 2026: pYM = 24,317  ≤ 24,319 → Year Index 0  (Transition)
Jul 2026: pYM = 24,318  ≤ 24,319 → Year Index 0
Aug 2026: pYM = 24,319  ≤ 24,319 → Year Index 0
Sep 2026: pYM = 24,320  > 24,319 → CEIL((24,320 − 24,319) / 12) = CEIL(0.083) = 1
Oct 2026: pYM = 24,321  → CEIL(2/12) = 1
...
Jun 2027: pYM = 24,329  → CEIL(10/12) = 1
```

**Source table:** `OC_ESTIMATION.transition_end_date`

---

## 3. Billed & Working Hours

### Formula

```
billed_hrs  = billable_hrs_per_day × working_days_in_month
working_hrs = billable_hrs_per_day × working_days_in_month
```

> In Estimation 18: 8 hrs/day × 21 days = **168 hrs/month**

**Source table:** `OC_EST_RLS_LINE.billable_hrs_per_day`

---

## 4. Labor Revenue

### Formula

```
labor_revenue = bill_rate_per_hr × billed_hrs × resource_count × (utilization_pct / 100)
```

### Example (Jun 2026)

```
= 92.8572 × 168 × 1 × (100/100)
= 92.8572 × 168
= $15,600.01
```

**Source table:** `OC_EST_RLS_LINE` → `bill_rate_per_hr`, `billed_hrs`, `resource_count`, `utilization_pct`

---

## 5. Gross Revenue & Net Revenue

### Formula

```
gross_revenue = labor_revenue + volume_revenue
discount      = gross_revenue × discount_pct  (if applicable)
net_revenue   = gross_revenue − discount
```

### Example (Jun 2026)

```
gross_revenue = 15,600.01 + 0      = $15,600.01
discount      = 0
net_revenue   = 15,600.01 − 0     = $15,600.01
```

> When discount_pct = 0: gross_revenue = net_revenue

**Source table:** `OC_EST_RLS_LINE`, `OC_EST_VOL_LINE`

---

## 6. Resource Cost

### Formula

```
resource_cost = corp_rate_per_hr × working_hrs × resource_count × (allocation_pct / 100)
```

### Example (Jun 2026)

```
= 71.4286 × 168 × 1 × (100/100)
= 71.4286 × 168
= $12,000.00
```

**Source table:** `OC_EST_RLS_LINE` → `corp_rate_per_hr`, `working_hrs`, `resource_count`, `allocation_pct`

---

## 7. Other Direct Costs

These are user-defined cost lines, entered per month.

### Types

| Cost Type | Rolls Into |
|---|---|
| Other Cost - Labor | `other_direct_labor` |
| Other Cost Non-Labor | `other_direct_non_labor` |

### Example (Jun 2026)

```
Other Cost lines (from OC_EST_OTHER_COST + OC_EST_OTHER_COST_MONTHLY):
  Row 1 (Non-Labor — Software/Trade):  $1,000  → other_direct_non_labor
  Row 2 (Labor — Shift Allowance):     $X      → other_direct_labor
  Row 3 (Labor — Shift Allowance):     $Y      → other_direct_labor
  X + Y = $11,000

other_direct_labor     = $11,000
other_direct_non_labor = $1,000
```

**Source tables:** `OC_EST_OTHER_COST` (definition), `OC_EST_OTHER_COST_MONTHLY` (monthly amounts)

---

## 8. Total Direct Cost

### Formula

```
total_direct_cost = resource_cost + other_direct_labor + other_direct_non_labor
```

### Example (Jun 2026)

```
= 12,000 + 11,000 + 1,000
= $24,000
```

---

## 9. Direct Gross Margin

### Formula

```
direct_gm = net_revenue − total_direct_cost
```

### Example (Jun 2026)

```
= 15,600.01 − 24,000
= −$8,399.99
```

---

## 10. % Cost Rates (from General Inputs)

Rates are applied to **net_revenue** based on the year index.

**Source table:** `OC_EST_GENERAL_INPUT` — one row per year_index per estimation.

### Rates for Estimation 18

| Cost Item | Column | Year 0 Rate | Year 1 Rate |
|---|---|---|---|
| Travel | `travel_pct` | 1% | 2% |
| Contingency | `contingency_pct` | 3% | 4% |
| Commission | `commission_pct` | 5% | 5% |
| Innovation Fund | `innovation_pct` | 6% | 6% |
| Mgmt Overhead | `mgmt_overhead_pct` | 7% | 8% |
| SGA | `sga_pct` | 9% | 10% |

### Formula

```
travel_cost       = net_revenue × travel_pct       / 100
contingency_cost  = net_revenue × contingency_pct  / 100
commission_cost   = net_revenue × commission_pct   / 100
innovation_cost   = net_revenue × innovation_pct   / 100
mgmt_overhead     = net_revenue × mgmt_overhead_pct/ 100
sga_cost          = net_revenue × sga_pct          / 100
```

### Example — Jun 2026 (Year Index 0, net_revenue = $15,600.01)

```
travel_cost      = 15,600.01 × 1% = $156.00
contingency_cost = 15,600.01 × 3% = $468.00
commission_cost  = 15,600.01 × 5% = $780.00
innovation_cost  = 15,600.01 × 6% = $936.00
mgmt_overhead    = 15,600.01 × 7% = $1,092.00
sga_cost         = 15,600.01 × 9% = $1,404.00
```

### Example — Sep 2026 (Year Index 1, net_revenue = $15,600.01)

```
travel_cost      = 15,600.01 × 2%  = $312.00
contingency_cost = 15,600.01 × 4%  = $624.00
commission_cost  = 15,600.01 × 5%  = $780.00
innovation_cost  = 15,600.01 × 6%  = $936.00
mgmt_overhead    = 15,600.01 × 8%  = $1,248.00
sga_cost         = 15,600.01 × 10% = $1,560.00
```

---

## 11. Gross Margin

### Formula

```
gross_margin = direct_gm − travel_cost − contingency_cost
             − commission_cost − innovation_cost − mgmt_overhead
```

### Example — Jun 2026 (Year 0)

```
= −8,399.99 − 156 − 468 − 780 − 936 − 1,092
= −8,399.99 − 3,432
= −$11,831.99
```

### Example — Sep 2026 (Year 1)

```
direct_gm = 15,600.01 − 46,000 = −30,399.99
= −30,399.99 − 312 − 624 − 780 − 936 − 1,248
= −30,399.99 − 3,900
= −$34,299.99
```

---

## 12. Operating Margin

### Formula

```
operating_margin = gross_margin − sga_cost
```

### Example — Jun 2026

```
= −11,831.99 − 1,404
= −$13,235.99
```

### Example — Sep 2026

```
= −34,299.99 − 1,560
= −$35,859.99
```

---

## 13. Total Cost

### Formula

```
total_cost = total_direct_cost
           + travel_cost + contingency_cost + commission_cost
           + innovation_cost + mgmt_overhead + sga_cost
```

### Example — Jun 2026

```
= 24,000 + 156 + 468 + 780 + 936 + 1,092 + 1,404
= 24,000 + 4,836
= $28,836
```

### Example — Sep 2026

```
= 46,000 + 312 + 624 + 780 + 936 + 1,248 + 1,560
= 46,000 + 5,460
= $51,460
```

---

## 14. Margin Percentages

### Formula

```
gross_margin_pct     = (gross_margin     / net_revenue) × 100
operating_margin_pct = (operating_margin / net_revenue) × 100
direct_gm_pct        = (direct_gm        / net_revenue) × 100
```

> The denominator is **net_revenue** (after discount), not gross_revenue.
> When discount = 0, gross_revenue = net_revenue and results are identical.

### Grand Total Example (Estimation 18, 13 months)

```
gross_revenue (total) = 15,600.01 × 13            = $202,800.13
gross_margin  (total) = sum of all 13 months       = −$155,606.87
gross_margin_pct      = −155,606.87 / 202,800.13  = −76.73%

operating_margin (total) = sum of all 13 months    = −$175,418.87
operating_margin_pct     = −175,418.87 / 202,800.13 = −86.50%

total_cost (total) = sum of all 13 months           = $378,219
```

---

## 15. Full Monthly P&L Table (Estimation 18)

| Month | YI | Net Rev | Res Cost | Oth Labor | Oth Non-Lab | Total Direct | Direct GM | Travel | Cont | Comm | Innov | Mgmt | Gross Margin | SGA | Op Margin | Total Cost |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Jun-26 | 0 | 15,600 | 12,000 | 11,000 | 1,000 | 24,000 | −8,400 | 156 | 468 | 780 | 936 | 1,092 | −11,832 | 1,404 | −13,236 | 28,836 |
| Jul-26 | 0 | 15,600 | 12,000 | 20,000 | 1,000 | 33,000 | −17,400 | 156 | 468 | 780 | 936 | 1,092 | −20,832 | 1,404 | −22,236 | 37,836 |
| Aug-26 | 0 | 15,600 | 12,000 | 11,000 | 10,000 | 33,000 | −17,400 | 156 | 468 | 780 | 936 | 1,092 | −20,832 | 1,404 | −22,236 | 37,836 |
| Sep-26 | 1 | 15,600 | 12,000 | 22,000 | 12,000 | 46,000 | −30,400 | 312 | 624 | 780 | 936 | 1,248 | −34,300 | 1,560 | −35,860 | 51,460 |
| Oct-26 | 1 | 15,600 | 12,000 | 0 | 0 | 12,000 | +3,600 | 312 | 624 | 780 | 936 | 1,248 | −300 | 1,560 | −1,860 | 17,460 |
| Nov-26 | 1 | 15,600 | 12,000 | 0 | 0 | 12,000 | +3,600 | 312 | 624 | 780 | 936 | 1,248 | −300 | 1,560 | −1,860 | 17,460 |
| Dec-26 | 1 | 15,600 | 12,000 | 11,111 | 0 | 23,111 | −7,511 | 312 | 624 | 780 | 936 | 1,248 | −11,411 | 1,560 | −12,971 | 28,571 |
| Jan-27 | 1 | 15,600 | 12,000 | 10,000 | 0 | 22,000 | −6,400 | 312 | 624 | 780 | 936 | 1,248 | −10,300 | 1,560 | −11,860 | 27,460 |
| Feb-27 | 1 | 15,600 | 12,000 | 10,000 | 12,000 | 34,000 | −18,400 | 312 | 624 | 780 | 936 | 1,248 | −22,300 | 1,560 | −23,860 | 39,460 |
| Mar-27 | 1 | 15,600 | 12,000 | 10,000 | 0 | 22,000 | −6,400 | 312 | 624 | 780 | 936 | 1,248 | −10,300 | 1,560 | −11,860 | 27,460 |
| Apr-27 | 1 | 15,600 | 12,000 | 12,000 | 0 | 24,000 | −8,400 | 312 | 624 | 780 | 936 | 1,248 | −12,300 | 1,560 | −13,860 | 29,460 |
| May-27 | 1 | 15,600 | 12,000 | 0 | 0 | 12,000 | +3,600 | 312 | 624 | 780 | 936 | 1,248 | −300 | 1,560 | −1,860 | 17,460 |
| Jun-27 | 1 | 15,600 | 12,000 | 0 | 0 | 12,000 | +3,600 | 312 | 624 | 780 | 936 | 1,248 | −300 | 1,560 | −1,860 | 17,460 |
| **TOTAL** | | **202,800** | **156,000** | **117,111** | **36,000** | **309,111** | **−106,311** | **3,588** | **7,644** | **10,140** | **12,168** | **15,756** | **−155,607** | **19,812** | **−175,419** | **378,219** |

---

## 16. Formula Summary (Quick Reference)

```
billed_hrs           = billable_hrs_per_day × working_days
working_hrs          = billable_hrs_per_day × working_days

labor_revenue        = bill_rate_per_hr × billed_hrs × resource_count × (utilization_pct/100)
gross_revenue        = labor_revenue + volume_revenue
net_revenue          = gross_revenue − discount

resource_cost        = corp_rate_per_hr × working_hrs × resource_count × (allocation_pct/100)
total_direct_cost    = resource_cost + other_direct_labor + other_direct_non_labor
direct_gm            = net_revenue − total_direct_cost

[All % costs below are applied to net_revenue, using the year_index GI row]
travel_cost          = net_revenue × travel_pct       / 100
contingency_cost     = net_revenue × contingency_pct  / 100
commission_cost      = net_revenue × commission_pct   / 100
innovation_cost      = net_revenue × innovation_pct   / 100
mgmt_overhead        = net_revenue × mgmt_overhead_pct/ 100
sga_cost             = net_revenue × sga_pct          / 100

gross_margin         = direct_gm − travel_cost − contingency_cost
                     − commission_cost − innovation_cost − mgmt_overhead
operating_margin     = gross_margin − sga_cost
total_cost           = total_direct_cost + travel_cost + contingency_cost
                     + commission_cost + innovation_cost + mgmt_overhead + sga_cost

gross_margin_pct     = (gross_margin     / net_revenue) × 100
operating_margin_pct = (operating_margin / net_revenue) × 100
```

---

## 17. Table-to-Formula Column Mapping

| P&L Line | Source Table | Key Columns |
|---|---|---|
| Labor Revenue | `OC_EST_RLS_LINE` | `bill_rate_per_hr`, `billed_hrs`, `resource_count`, `utilization_pct` |
| Resource Cost | `OC_EST_RLS_LINE` | `corp_rate_per_hr`, `working_hrs`, `resource_count`, `allocation_pct` |
| Other Direct Labor | `OC_EST_OTHER_COST_MONTHLY` | `monthly_amount` where cost_type = Labor |
| Other Direct Non-Labor | `OC_EST_OTHER_COST_MONTHLY` | `monthly_amount` where cost_type = Non-Labor |
| % Cost Rates | `OC_EST_GENERAL_INPUT` | `travel_pct`, `contingency_pct`, `commission_pct`, `innovation_pct`, `mgmt_overhead_pct`, `sga_pct` |
| Year Index | `OC_ESTIMATION` | `transition_end_date` → determines which GI row applies |
| Output (all computed) | `OC_EST_PNL_MONTHLY` | All P&L columns, one row per month |

---

*Generated: 2026-06-18 | Estimation 18 | Currency: USD | Stack: Oracle ORDS + VBCS*
