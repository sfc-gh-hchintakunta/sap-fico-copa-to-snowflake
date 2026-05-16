# SAP CO-PA (COPA) Table Mapping → Snowflake

Reference for **COPA tables** and related FICO objects used in **profitability across Segment, Customer, Product, Region**.

> Replace `xxxx` with your **operating concern** (e.g. `CE1100` for OC `1000`). Validate in `SE11` / `DD03L`.

---

## 1. Core CO-PA Tables

| SAP Table | Description | Grain | Snowflake Bronze | Refresh |
|-----------|-------------|-------|------------------|---------|
| **CE1xxxx** | Actual CO-PA line items | Document line + characteristics + value fields | `bronze.sap_ce1_<oc>` | Delta / CDC |
| **CE2xxxx** | Plan CO-PA line items | Same structure as CE1 (plan) | `bronze.sap_ce2_<oc>` | Delta / CDC |
| **CE3xxxx** | Segment database (char. combinations) | Characteristic combo keys | `bronze.sap_ce3_<oc>` | Weekly / on change |
| **CE4xxxx** | Planning / derivation framework | Planning structure | `bronze.sap_ce4_<oc>` | On change |
| **CE41000** etc. | Operating-concern-specific naming | Varies | Match SAP name | — |

### CE1xxxx — Key field groups (typical)

| Field group | Examples | Maps to |
|-------------|----------|---------|
| **Keys** | `MANDT`, `PAOBJNR`, `PASUBNR`, `BELNR`, `POSNR` | Surrogate / document keys |
| **Time** | `GJAHR`, `PERDE` / `PERIO` | `dim_time` |
| **Org** | `BUKRS`, `WERKS`, `GSBER`, `PRCTR` | Company, plant, segment |
| **Customer** | `KNDNR`, `KDGRP`, `KMLAND` | `dim_customer`, `dim_region` |
| **Product** | `ARTNR`, `MATKL`, `SPART` | `dim_product` |
| **Custom** | `WW001` … `WW999` | Often **segment** or industry attrs |
| **Value fields** | `VV001` … `VVnnn` (wide) | Unpivot → measures |
| **Currency** | `WAERS`, amount fields | `amount_lc`, FX to `amount_gc` |

---

## 2. S/4HANA — Universal Journal

| SAP Table | Description | Snowflake Bronze | Use |
|-----------|-------------|------------------|-----|
| **ACDOCA** | Universal Journal line items | `bronze.sap_acdoca` | Reconcile CO-PA ↔ FI; optional primary fact source |
| **ACDOCA** fields | `RACCT`, `RBUKRS`, `GJAHR`, `POPER`, `KNDNR`, `MATNR`, `PRCTR`, `SEGMENT` | Silver mapping | Segment / customer / product / region |

Filter `ACDOCA` with CO-PA-relevant document types / ledger per your SAP config.

---

## 3. Master Data & Hierarchies

| Dimension | SAP Tables | Key fields | Snowflake Silver |
|-----------|------------|------------|------------------|
| **Customer** | `KNA1`, `KNVV`, `KNVP` | `KUNNR`, sales org, group | `silver.dim_customer` |
| **Product** | `MARA`, `MVKE`, `MVKT` | `MATNR`, `MATKL`, division | `silver.dim_product` |
| **Region** | `T005`, `TVKO`, `TVBUR`, `TVKGR` | Country, sales office, district | `silver.dim_region` |
| **Segment** | `CEPC`, `CEPCT`, `PRCTR` | Profit center, segment text | `silver.dim_segment` |
| **Hierarchy** | `SETNODE`, `SETLEAF` (if used) | Set-based hierarchies | `silver.dim_*_hierarchy` |

Preserve **leading zeros** on `KUNNR`, `MATNR` in Bronze (`VARCHAR`).

---

## 4. Characteristic → Business Dimension Mapping Template

Fill per implementation:

| Business dimension | SAP characteristic | SAP field | Notes |
|--------------------|-------------------|-----------|-------|
| **Segment** | Profit Center | `PRCTR` | Or `WW010` |
| **Segment** | Division | `SPART` | Product division as segment proxy |
| **Customer** | Customer | `KNDNR` | Sold-to |
| **Customer** | Customer group | `KDGRP` | Roll-up attribute |
| **Product** | Material | `ARTNR` / `MATNR` | |
| **Product** | Material group | `MATKL` | |
| **Region** | Sales org | `VKORG` | |
| **Region** | Country | `LAND1` / `KMLAND` | |
| **Region** | Sales district | `BZIRK` | |

---

## 5. Value Field Mapping Template

| SAP value field | Business name | Snowflake `value_field_code` | Sign |
|-----------------|---------------|------------------------------|------|
| `VV001` | Revenue | `REVENUE` | + |
| `VV002` | Sales deductions | `SALES_DEDUCTIONS` | − |
| `VV010` | COGS | `COGS` | − |
| `VV020` | Contribution margin I | `CM1` | derived |
| … | (from KEA0 customizing) | … | … |

**Unpivot pattern:** wide `VV*` columns → rows in `fact_copa_profitability`.

---

## 6. Related CO / FI Tables (reconciliation)

| SAP Table | Purpose | Snowflake |
|-----------|---------|-----------|
| `BKPF` / `BSEG` | FI documents | `bronze.sap_bkpf`, `bronze.sap_bseg` |
| `COEP` | CO line items | `bronze.sap_coep` |
| `FAGLFLEXA` | New GL (ECC) | `bronze.sap_faglflexa` |
| `KE24N` extract | Report snapshot | Optional one-off load |

---

## 7. Complexity Summary

| Object | Complexity | Notes |
|--------|------------|-------|
| CE1 actual load | Medium | Wide tables, many WW* columns |
| CE2 plan load | Medium | Version / record type logic |
| Value field unpivot | Medium | 50+ columns possible |
| Hierarchies (SETNODE) | High | Recursive tree in SQL |
| Allocations | High | Prefer SAP-posted lines for MVP |
| ACDOCA (S/4) | Medium | Large volume; cluster by period |
| Security (RAP) | Medium | Map SAP auth objects to roles |

---

## 8. Naming Conventions (Snowflake)

| SAP | Snowflake |
|-----|-----------|
| `CE1100` | `bronze.sap_ce1_1000` |
| `KUNNR` | `customer_id` (VARCHAR) |
| `MATNR` / `ARTNR` | `product_id` |
| `PRCTR` | `profit_center_id` |
| `GJAHR` / `PERIO` | `fiscal_year` / `fiscal_period` |
| `VV001` | `value_field_code = 'VV001'` after unpivot |
