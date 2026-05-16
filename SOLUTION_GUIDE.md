# Solution Guide: SAP FICO CO-PA Profitability on Snowflake

**Version:** 1.0  
**Scope:** FICO / Controlling — Profitability Analysis (CO-PA) across Segment, Customer, Product, Region  
**Target platform:** Snowflake (lakehouse + semantic layer + optional Cortex Analyst)

---

## 1. Executive Summary

SAP **CO-PA (Controlling – Profitability Analysis)** stores operational profitability at a granular level using **characteristics** (dimensions) and **value fields** (measures). Organizations routinely report margin by **segment**, **customer**, **product**, and **region** — often sourced from **COPA tables** (`CE1*`, `CE2*`, `CE3*`, `CE4*`) and linked FI/CO documents.

This guide defines how to:

1. **Replicate** SAP CO-PA and related FICO master data into Snowflake  
2. **Model** a conformed dimensional profitability mart  
3. **Replace or augment** SAP COPA reports, KE30, and BW queries  
4. **Govern** multi-company / multi-region access in Snowflake  
5. **Expose** profitability through SQL, Dynamic Tables, dashboards, and Cortex Analyst  

---

## 2. Business Requirements

### 2.1 Analytical questions to support

| Question type | Example |
|---------------|---------|
| Margin by dimension | Contribution margin by **segment** and **quarter** |
| Customer profitability | Top / bottom customers by net margin % |
| Product mix | Margin by **product hierarchy** (family → SKU) |
| Regional performance | Revenue and margin by **region** vs plan |
| Drill-down | Region → Country → Sales district → Customer |
| Plan vs actual | CO-PA plan (`CE2*`) vs actual (`CE1*`) |
| Allocation trace | Freight / overhead allocated to COPA lines |

### 2.2 Non-functional requirements

| Requirement | Typical target |
|-------------|----------------|
| Latency | Daily batch (T+1) or near-real-time for operational COPA |
| Grain | Document / line-item grain preserved in Silver; Gold aggregates for BI |
| History | Full fiscal-year history + multi-year trend |
| Currency | Group currency + local currency with FX conversion table |
| Security | Company code, region, segment-based row access |
| Audit | Source document number, SAP user, load timestamp on every row |

---

## 3. SAP CO-PA Concepts (Source)

### 3.1 Operating concern and COPA types

| Concept | Description |
|---------|-------------|
| **Operating concern** | Container for CO-PA; drives table suffix (`CE1100`, `CE1200`, …) |
| **Account-based CO-PA** | Links to G/L accounts; strong FI integration |
| **Costing-based CO-PA** | Uses **value fields**; strong SD / manufacturing linkage |
| **Characteristics** | Up to 50+ dimensions (customer, product, region, segment, WW* custom fields) |
| **Value fields** | Revenue, discounts, COGS, variances, quantities, etc. |

### 3.2 Primary COPA tables

| Table pattern | Purpose | Snowflake landing |
|---------------|---------|-------------------|
| **`CE1xxxx`** | Actual line items (period, characteristics, value fields) | `bronze.sap_ce1_*` |
| **`CE2xxxx`** | Plan line items | `bronze.sap_ce2_*` |
| **`CE3xxxx`** | Segment-level database (characteristic combinations) | `bronze.sap_ce3_*` |
| **`CE4xxxx`** | Characteristic derivation / planning framework | `bronze.sap_ce4_*` |
| **`ACDOCA`** | Universal Journal (S/4) — FI/CO/CO-PA postings | `bronze.sap_acdoca` |
| **`COEP` / `COEJ`** | CO line items (supporting reconciliation) | `bronze.sap_coep` |

> **Note:** `xxxx` = operating concern ID. Inventory **all** `CE1*` tables in your SAP dictionary (`DD03L` / `SE11`).

### 3.3 Standard characteristics (map to your dimensions)

| Business dimension | Common SAP fields | Master data |
|--------------------|-------------------|-------------|
| **Customer** | `KNDNR`, `KDGRP`, payer, ship-to | `KNA1`, `KNVV`, `KNVP` |
| **Product** | `ARTNR`, `MATKL`, product hierarchy | `MARA`, `MVKE`, `MVKT` |
| **Region** | `BZIRK`, `VKORG`, `VTWEG`, country | `T005`, sales org tables |
| **Segment** | Profit center `PRCTR`, segment (WW*), division | `CEPC`, `T25xx` custom |
| **Time** | `PERIO`, `GJAHR`, posting date | Fiscal calendar |
| **Org** | `BUKRS`, `WERKS`, `GSBER` | Company code, plant |

Custom characteristics (`WW001` … `WW999`) often hold **segment** or industry-specific attributes — document each in `references/copa-table-mapping.md`.

### 3.4 Value fields (measures)

Examples (names vary by operating concern configuration):

| Value field | Typical meaning |
|-------------|-----------------|
| `VV001` / `ERLOS` | Revenue |
| `VV002` | Sales deductions |
| `VV010` | Cost of goods sold |
| `VV020` | Contribution margin I |
| `VV030` | Freight / logistics |
| `VV040` | Fixed cost allocation |

Extract the **value field catalog** from SAP customizing (KEA0 / KETAB) and map to Snowflake column names in `dim_copa_value_field`.

---

## 4. Target Architecture on Snowflake

```
┌─────────────────────────────────────────────────────────────────────────┐
│  SAP ECC / S/4HANA                                                       │
│  CE1*  CE2*  CE3*  CE4*  ACDOCA  KNA1  MARA  CEPC  + customizing       │
└───────────────────────────────┬─────────────────────────────────────────┘
                                │  ODP / SLT / CDC / ETL (Fivetran, SNP, …)
                                ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  BRONZE — raw SAP replica (VARIANT OK for sparse WW* columns)           │
│  bronze.sap_ce1_<operating_concern>   bronze.sap_kna1   …              │
└───────────────────────────────┬─────────────────────────────────────────┘
                                │  conform keys, decode IDs, unpivot value fields
                                ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  SILVER — conformed dimensions + fact at document/line grain            │
│  dim_customer  dim_product  dim_region  dim_segment  dim_time             │
│  fact_copa_line_item (characteristics as FKs + measures)                │
└───────────────────────────────┬─────────────────────────────────────────┘
                                │  aggregates, allocations, plan vs actual
                                ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  GOLD — profitability marts                                              │
│  agg_profitability_segment   agg_profitability_customer                 │
│  agg_profitability_product   agg_profitability_region                   │
│  vw_plan_vs_actual_copa                                                  │
└───────────────────────────────┬─────────────────────────────────────────┘
                                │
        ┌───────────────────────┼───────────────────────┐
        ▼                       ▼                       ▼
   Tableau / Power BI      Cortex Analyst          Snowflake Tasks
   Streamlit dashboards    (semantic YAML)         (close / allocations)
```

### 4.1 Design principles

1. **Preserve COPA line grain** in Silver for audit and allocation replay.  
2. **Unpivot wide value fields** (`VV001`…`VVnnn`) to rows `(value_field_code, amount)` for flexible margin math.  
3. **Conform dimensions** once — reuse across segment / customer / product / region marts.  
4. **Pre-compute hot aggregates** in Gold or Dynamic Tables for sub-second BI.  
5. **Separate plan and actual** (`record_type` = `ACTUAL` | `PLAN`) with shared dimensions.  

---

## 5. Dimensional Model (Gold Layer)

### 5.1 Fact table: `gold.fact_copa_profitability`

| Column | Type | Description |
|--------|------|-------------|
| `copa_line_sk` | NUMBER | Surrogate key |
| `operating_concern` | VARCHAR | SAP operating concern |
| `document_number` | VARCHAR | CO-PA document / reference |
| `line_number` | NUMBER | Line id |
| `fiscal_year` | NUMBER | `GJAHR` |
| `fiscal_period` | NUMBER | `PERIO` |
| `posting_date` | DATE | Derived posting date |
| `record_type` | VARCHAR | `ACTUAL` / `PLAN` |
| `segment_sk` | NUMBER | FK → `dim_segment` |
| `customer_sk` | NUMBER | FK → `dim_customer` |
| `product_sk` | NUMBER | FK → `dim_product` |
| `region_sk` | NUMBER | FK → `dim_region` |
| `company_code` | VARCHAR | `BUKRS` |
| `value_field_code` | VARCHAR | SAP value field |
| `amount_lc` | NUMBER(38,2) | Local currency |
| `amount_gc` | NUMBER(38,2) | Group currency |
| `quantity` | NUMBER | Optional quantity value field |
| `currency_lc` | VARCHAR | Document currency |
| `source_system` | VARCHAR | `SAP_ECC` / `SAP_S4` |
| `sap_load_ts` | TIMESTAMP_NTZ | Bronze load time |

**Cluster by:** `(fiscal_year, fiscal_period, segment_sk)` or `(posting_date, company_code)`.

### 5.2 Dimension tables

| Dimension | Role | Hierarchy examples |
|-----------|------|-------------------|
| `dim_segment` | Business segment / profit center tree | Division → Segment → Sub-segment |
| `dim_customer` | Sold-to, ship-to, customer group | Group → Country customer → Account |
| `dim_product` | Material / SKU / product line | Category → Family → SKU |
| `dim_region` | Geo + sales org | Theater → Region → Country → District |
| `dim_time` | Fiscal calendar | Year → Quarter → Period |
| `dim_value_field` | CO-PA measure dictionary | Revenue, COGS, Margin, … |

See [references/dimensional-model.md](references/dimensional-model.md) for full attribute lists and SCD strategy.

### 5.3 Pre-built aggregate tables (recommended)

| Mart | Grain | Use case |
|------|-------|----------|
| `agg_margin_by_segment_period` | Segment × Month | Executive segment P&L |
| `agg_margin_by_customer_period` | Customer × Month | Account profitability |
| `agg_margin_by_product_period` | Product × Month | Portfolio margin |
| `agg_margin_by_region_period` | Region × Month | Geo performance |
| `agg_margin_4d_period` | Segment × Customer × Product × Region × Month | Detailed pivot (controlled size) |

Use **Dynamic Tables** with `TARGET_LAG` when aggregates must stay fresh without manual task chains.

---

## 6. COPA → Snowflake Mapping Workflow

### Phase 1 — Discover (SAP side)

- [ ] List operating concern(s) and COPA type (account- vs costing-based)  
- [ ] Export `CE1*` / `CE2*` table list from `DD02L` / `DD03L`  
- [ ] Document all **characteristics** used for Segment / Customer / Product / Region  
- [ ] Export **value field** catalog and formulas (KE30 layout)  
- [ ] Identify plan version(s) and record types  
- [ ] Map currencies, valuation, and translation (group vs local)  

### Phase 2 — Ingest (Bronze)

- [ ] Replicate COPA tables with CDC or periodic full+delta  
- [ ] Replicate master data (`KNA1`, `MARA`, `CEPC`, hierarchies)  
- [ ] Land `ACDOCA` (S/4) for reconciliation to FI  
- [ ] Store SAP keys as `VARCHAR` (preserve leading zeros on `KNDNR`, `ARTNR`)  

### Phase 3 — Transform (Silver)

- [ ] Build conformed dimensions with SCD2 where hierarchies change  
- [ ] Resolve unknown / `#` dimension members to default rows  
- [ ] Unpivot value fields → tall fact format  
- [ ] Apply FX to `amount_gc` using corporate rate table  
- [ ] Reconcile sums to SAP KE30 / FI-GL by period and company code  

### Phase 4 — Publish (Gold)

- [ ] Create aggregate marts per dimension + combined 4D mart  
- [ ] Implement plan vs actual and variance calculations  
- [ ] Add Row Access Policies (region, company code)  
- [ ] Deploy semantic model for Cortex Analyst  
- [ ] Cut over dashboards with parallel run vs SAP  

Detailed checklist: [docs/migration-checklist.md](docs/migration-checklist.md).

---

## 7. Profitability Calculations

### 7.1 Standard margin stack

```text
Gross Revenue          (value field: revenue)
− Sales Deductions     (discounts, rebates)
= Net Revenue
− COGS                 (standard / actual cost)
= Gross Margin
− Variable Logistics     (optional value field)
= Contribution Margin I
− Allocated Fixed Cost   (from allocation run)
= Contribution Margin II / Operating Margin
```

Implement as a **view** or **semantic model metrics** over unpivoted `fact_copa_profitability`.

### 7.2 Allocation in Snowflake

SAP allocations (assessment cycles, top-down distribution) can be:

| Approach | When to use |
|----------|-------------|
| **Replicate SAP result** | Load post-allocation `CE1*` only — fastest MVP |
| **Rebuild in Snowpark** | Need flexible what-if allocations in Snowflake |
| **Hybrid** | SAP actuals + Snowflake scenarios for planning |

For MVP, **load SAP-allocated COPA lines**; add Snowpark allocation engine in phase 2.

---

## 8. Security & Governance

| SAP control | Snowflake equivalent |
|-------------|---------------------|
| Company code authorization | Row Access Policy on `company_code` |
| Sales org / region | RAP using `dim_region` + user mapping table |
| Profit center / segment | RAP or secure views per `dim_segment` |
| Masking sensitive customer | Column masking on customer name |
| Audit trail | `ACCESS_HISTORY` + `sap_load_ts` + `document_number` |

---

## 9. Reporting & Consumption

| SAP report / tool | Snowflake replacement |
|-------------------|----------------------|
| KE30 (line item display) | SQL on `fact_copa_profitability` + filters |
| KE24 / margin analysis | Gold aggregate tables + BI tool |
| COPA InfoStructures (BW) | Deprecated → Snowflake marts |
| Fiori Profitability apps | Streamlit / Power BI on Gold |
| Ad hoc analysis | **Cortex Analyst** on semantic model |

Sample semantic questions:

- *"Show contribution margin by segment for Q4 FY24 vs plan."*  
- *"Top 10 customers by negative margin in EMEA."*  
- *"Product family margin trend for last 8 quarters."*  

---

## 10. Reconciliation

| Check | SAP source | Snowflake | Tolerance |
|-------|------------|-----------|-----------|
| Revenue by period / BUKRS | KE30 / FI-GL | `SUM(amount) WHERE value_field = 'REV'` | ±0.01% |
| Line count | `CE1*` row count | `COUNT(*)` Bronze vs Silver | Exact |
| Customer key match | `KNDNR` not in `KNA1` | Silver DQ report | < 0.1% |
| Plan vs actual | `CE2*` vs `CE1*` | `record_type` split | Exact |

---

## 11. Implementation Timeline (indicative)

| Phase | Duration | Deliverable |
|-------|----------|-------------|
| Discover & design | 2–4 weeks | COPA inventory, target model sign-off |
| Bronze ingest | 2–3 weeks | CE1* + master data in Snowflake |
| Silver model | 3–5 weeks | Dimensions + `fact_copa_line_item` |
| Gold marts | 2–3 weeks | 4 dimension aggregates + reconciliation |
| BI + semantic | 2 weeks | Dashboards + Cortex Analyst |
| Parallel run & cutover | 2–4 weeks | Sign-off, SAP report decommission plan |

---

## 12. Reference Documents

| Document | Contents |
|----------|----------|
| [references/copa-table-mapping.md](references/copa-table-mapping.md) | CE1/2/3/4, ACDOCA, master data field mapping |
| [references/dimensional-model.md](references/dimensional-model.md) | Star schema, hierarchies, unpivot pattern |
| [references/sap-fico-object-mapping.md](references/sap-fico-object-mapping.md) | FI/CO/CO-PA objects → Snowflake |
| [docs/architecture.md](docs/architecture.md) | Pipeline detail, tools, CDC |
| [docs/sample-ddl.sql](docs/sample-ddl.sql) | DDL templates |
| [examples/profitability-queries.sql](examples/profitability-queries.sql) | Sample analytics SQL |

---

## 13. Agent Skill Usage

Install `SKILL.md` as a Cursor/Cortex skill. The agent will:

1. Ask which operating concern and COPA type you use  
2. Map your Segment / Customer / Product / Region characteristics  
3. Propose Bronze → Silver → Gold models and DDL  
4. Generate reconciliation and security patterns  

---

*This guide is source-system oriented; table names (`CE1xxxx`) must be validated against your SAP implementation.*
