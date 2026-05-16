---
name: sap-fico-copa-to-snowflake
description: >
  SAP FICO and CO-PA (COPA) profitability migration to Snowflake. Use when the user
  asks about: SAP to Snowflake FICO, CO-PA migration, COPA tables CE1 CE2 CE3 CE4,
  profitability by segment customer product region, SAP controlling profitability,
  KE30 replacement, account-based or costing-based CO-PA, operating concern,
  CO-PA value fields, ACDOCA profitability, SAP margin analysis on Snowflake,
  dimensional profitability model, fact_copa, segment profitability, customer
  profitability, product margin, regional P&L, plan vs actual CO-PA, allocation
  COPA, FINSERV profitability (if SAP-sourced), S/4HANA CO-PA lakehouse.
---

# SAP FICO CO-PA → Snowflake: Profitability Solution

## Overview

Guides migration and greenfield design for **SAP Controlling Profitability Analysis (CO-PA)** on Snowflake, with profitability reporting across:

- **Segment** (profit center, division, operating segment, WW* characteristics)
- **Customer** (`KNDNR`, customer hierarchy)
- **Product** (`ARTNR`, material / product hierarchy)
- **Region** (sales org, country, district, geo hierarchy)

**Load** `SOLUTION_GUIDE.md` for end-to-end architecture and phases.  
**Load** `references/copa-table-mapping.md` for COPA table inventory.  
**Load** `references/dimensional-model.md` for star schema and aggregates.  
**Load** `references/sap-fico-object-mapping.md` for FI/CO object mapping.

---

## Workflow

### Step 1: Identify SAP CO-PA Context

Ask the user:

```
1. SAP version? (ECC vs S/4HANA)
2. CO-PA type? (Account-based vs Costing-based)
3. Operating concern ID(s)? (determines CE1xxxx table names)
4. Which characteristics map to Segment, Customer, Product, Region?
5. Scope: Actual only, or Plan (CE2*) and allocations too?
6. Extraction method? (ODP, SLT, batch ETL, existing lake)
```

**STOP**: Confirm before proposing DDL.

---

### Step 2: Inventory COPA Tables

**Load** `references/copa-table-mapping.md`.

For each operating concern:

1. List `CE1*`, `CE2*`, `CE3*`, `CE4*` tables  
2. Map WW* / standard characteristics → Segment, Customer, Product, Region  
3. List value fields (revenue, COGS, margin, quantities)  
4. Note S/4 `ACDOCA` if Universal Journal is source of truth  

---

### Step 3: Design Snowflake Model

**Load** `references/dimensional-model.md`.

Deliver:

1. Bronze table list (raw SAP replica)  
2. Silver: `dim_segment`, `dim_customer`, `dim_product`, `dim_region`, `fact_copa_line_item`  
3. Gold aggregates per dimension + optional 4D mart  
4. Unpivot strategy for value fields  
5. Plan vs actual handling (`record_type`)  

**STOP**: Review model with user before DDL generation.

---

### Step 4: Generate DDL & Pipelines

Use patterns from `docs/sample-ddl.sql`:

- Clustered fact on `(fiscal_year, fiscal_period)` or `posting_date`  
- Dynamic Tables for `agg_margin_by_*` marts  
- Tasks for daily COPA load after SAP close  

Map SAP extract schedules → Snowflake Tasks (CRON after SAP batch).

---

### Step 5: Security & Reconciliation

1. Row Access Policies by `company_code`, `region_sk`, or `segment_sk`  
2. Reconciliation SQL: Snowflake sums vs KE30 / FI-GL by period  
3. Data quality: orphan keys (`KNDNR` not in `dim_customer`)  

**STOP**: Present reconciliation queries before cutover.

---

### Step 6: Consumption Layer

Propose:

- BI dashboards (segment / customer / product / region tabs)  
- Cortex Analyst semantic model over Gold marts  
- Sample queries from `examples/profitability-queries.sql`  

---

## Stopping Points

- Scope and operating concern confirmed  
- Dimensional model approved  
- DDL reviewed  
- Reconciliation signed off  

## Output

- COPA table mapping table  
- Snowflake medallion architecture diagram  
- Dimension + fact DDL  
- Gold aggregate DDL / Dynamic Table definitions  
- Reconciliation and RAP examples  
- Profitability SQL by dimension  
