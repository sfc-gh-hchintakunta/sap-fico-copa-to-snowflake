# Dimensional Profitability Model (Snowflake)

Star schema for **CO-PA profitability** across **Segment**, **Customer**, **Product**, and **Region**.

---

## 1. Model Diagram

```
                    ┌─────────────┐
                    │  dim_time   │
                    └──────┬──────┘
                           │
┌─────────────┐   ┌────────┴────────────────────────┐   ┌─────────────┐
│ dim_segment │───┤                                   ├───│ dim_product │
└─────────────┘   │     fact_copa_profitability       │   └─────────────┘
                  │     (line grain, unpivoted VF)    │
┌─────────────┐   │                                   │   ┌─────────────┐
│dim_customer │───┤                                   ├───│ dim_region  │
└─────────────┘   └───────────────────────────────────┘   └─────────────┘
                           │
                    ┌──────┴──────┐
                    │dim_value_field│
                    └─────────────┘
```

---

## 2. Fact: `silver.fact_copa_line_item`

**Grain:** One row per CO-PA document line × value field (after unpivot).

| Column | Type | Description |
|--------|------|-------------|
| `copa_line_sk` | NUMBER IDENTITY | Surrogate key |
| `operating_concern` | VARCHAR(4) | OC id |
| `copa_doc_number` | VARCHAR | SAP document |
| `copa_line_number` | NUMBER | Line |
| `fiscal_year` | NUMBER(4) | |
| `fiscal_period` | NUMBER(2) | |
| `posting_date` | DATE | |
| `record_type` | VARCHAR(10) | `ACTUAL`, `PLAN` |
| `plan_version` | VARCHAR | Nullable |
| `segment_sk` | NUMBER | FK |
| `customer_sk` | NUMBER | FK |
| `product_sk` | NUMBER | FK |
| `region_sk` | NUMBER | FK |
| `company_code` | VARCHAR(4) | `BUKRS` |
| `profit_center` | VARCHAR(10) | Denormalized for audit |
| `value_field_code` | VARCHAR(20) | SAP VV* code |
| `amount_lc` | NUMBER(38,2) | Local currency |
| `amount_gc` | NUMBER(38,2) | Group currency |
| `quantity` | NUMBER(18,3) | If applicable |
| `unit_of_measure` | VARCHAR(3) | |
| `currency_lc` | VARCHAR(3) | |
| `sap_source_table` | VARCHAR | `CE1xxxx` |
| `sap_load_ts` | TIMESTAMP_NTZ | |

```sql
CLUSTER BY (fiscal_year, fiscal_period, company_code);
```

---

## 3. Dimensions

### 3.1 `silver.dim_segment`

| Attribute | Source | Hierarchy |
|-----------|--------|-----------|
| `segment_sk` | Surrogate | |
| `profit_center` | `PRCTR` | Leaf |
| `segment_code` | `WW*` or `SEGMENT` | |
| `segment_name` | `CEPCT` / text tables | |
| `division` | `SPART` | Parent |
| `business_unit` | Custom | Parent |
| `is_active` | | SCD2 |
| `valid_from` / `valid_to` | | SCD2 |

### 3.2 `silver.dim_customer`

| Attribute | Source |
|-----------|--------|
| `customer_sk` | Surrogate |
| `customer_id` | `KUNNR` |
| `customer_name` | `KNA1-NAME1` |
| `customer_group` | `KDGRP` |
| `industry` | `BRSCH` |
| `parent_customer_id` | Hierarchy |
| `country` | `LAND1` |

### 3.3 `silver.dim_product`

| Attribute | Source |
|-----------|--------|
| `product_sk` | Surrogate |
| `product_id` | `MATNR` / `ARTNR` |
| `product_name` | `MAKT` |
| `material_group` | `MATKL` |
| `product_family` | Hierarchy |
| `division` | `SPART` |

### 3.4 `silver.dim_region`

| Attribute | Source |
|-----------|--------|
| `region_sk` | Surrogate |
| `sales_org` | `VKORG` |
| `country_code` | `LAND1` |
| `sales_district` | `BZIRK` |
| `theater` | Roll-up (EMEA, AMER, APJ) |
| `region_name` | Text |

### 3.5 `silver.dim_value_field`

Dictionary of CO-PA measures from SAP customizing.

| Column | Description |
|--------|-------------|
| `value_field_code` | `VV001` |
| `value_field_name` | Revenue, COGS, … |
| `sign_convention` | `+1` / `-1` |
| `is_statistical` | BOOLEAN |
| `margin_layer` | `REVENUE`, `COGS`, `CM1`, … |

---

## 4. Gold Aggregate Tables

### 4.1 Single-dimension marts

```sql
-- Pattern: agg_margin_by_<dimension>_period
SELECT
  d.fiscal_year,
  d.fiscal_period,
  s.segment_code,
  s.segment_name,
  SUM(CASE WHEN vf.margin_layer = 'REVENUE' THEN f.amount_gc END) AS revenue_gc,
  SUM(CASE WHEN vf.margin_layer = 'COGS'     THEN f.amount_gc END) AS cogs_gc,
  revenue_gc - cogs_gc AS gross_margin_gc
FROM silver.fact_copa_line_item f
JOIN silver.dim_segment s ON f.segment_sk = s.segment_sk
JOIN silver.dim_value_field vf ON f.value_field_code = vf.value_field_code
JOIN silver.dim_time d ON ...
WHERE f.record_type = 'ACTUAL'
GROUP BY 1,2,3,4;
```

Repeat for `dim_customer`, `dim_product`, `dim_region`.

### 4.2 Four-dimension mart (controlled cardinality)

`gold.agg_profitability_4d` — grain:

`(fiscal_year, fiscal_period, segment_sk, customer_sk, product_sk, region_sk)`

Use only if row counts are bounded (filter top customers / active products) or use **Dynamic Table** with refresh lag.

---

## 5. Unpivot Value Fields (Silver transform)

```sql
-- Conceptual: CE1 wide → tall
SELECT
  ce.copa_doc_number,
  ce.fiscal_year,
  vf.value_field_code,
  ce.amount AS amount_lc
FROM bronze.sap_ce1_1000 ce
UNPIVOT (
  amount FOR value_field_code IN (
    VV001, VV002, VV010, VV020  -- list from customizing
  )
) AS u
JOIN silver.dim_value_field vf ON u.value_field_code = vf.value_field_code
WHERE amount <> 0;
```

---

## 6. Plan vs Actual

| `record_type` | Bronze source |
|---------------|---------------|
| `ACTUAL` | `CE1xxxx` |
| `PLAN` | `CE2xxxx` |

Unified in one fact with `plan_version` for multiple plan scenarios.

---

## 7. Unknown / Default Members

| Dimension | Unknown key | `segment_sk = 0` label |
|-----------|-------------|------------------------|
| All | `*_sk = 0` | `Unknown` / `Not assigned` |

Map SAP blank or `#` characteristics to sk `0` — never drop lines silently.

---

## 8. SCD Strategy

| Dimension | Type | Reason |
|-----------|------|--------|
| Customer | SCD2 | Name / group changes |
| Product | SCD2 | Material group changes |
| Segment | SCD2 | Profit center reorganizations |
| Region | SCD1 | Rarely changes at district level |
| Time | Role-playing | `date_sk`, `posting_date` |
