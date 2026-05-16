# Architecture: SAP CO-PA Profitability on Snowflake

## 1. Data Flow

```
SAP (CE1*, CE2*, master data)
    → Extract (ODP / SLT / ETL partner)
    → Bronze (VARIANT + VARCHAR keys)
    → Silver (dims + unpivoted fact)
    → Gold (aggregates + recon)
    → BI / Cortex Analyst
```

## 2. Extraction Options

| Method | Latency | Best for |
|--------|---------|----------|
| **SAP ODP** (Operational Data Provisioning) | Near-real-time to hours | S/4, modern extracts |
| **SLT** (SAP LT Replication) | Real-time CDC | ECC / S/4 with LT |
| **Batch ETL** (Fivetran, SNP, custom) | Daily T+1 | Most COPA migrations |
| **BW extract** | Batch | Transitional; prefer native CE1* |

Land **full history** once, then **delta** on `changed_on` / CDC metadata if available.

## 3. Bronze Layer Rules

1. **No transforms** except soft metadata (`_sap_load_ts`, `_source_file`).  
2. Store `KUNNR`, `MATNR`, `PRCTR` as `VARCHAR` with leading zeros.  
3. Keep all `WW*` columns even if sparse (or `OBJECT` for JSON-style landing).  
4. Partition external tables / cluster by `GJAHR`, `PERIO` if native tables.

## 4. Silver Layer Rules

1. Build **unknown dimension** rows (`sk = 0`).  
2. **Unpivot** value fields to tall format.  
3. Apply **FX** using `ref_fx_rates (from_currency, to_currency, rate_date, rate)`.  
4. Enforce **referential integrity** reports (orphan keys → DQ table).

## 5. Gold Layer Rules

1. One aggregate table per primary dimension (segment, customer, product, region).  
2. Optional **4D** mart with cardinality controls.  
3. **Plan vs actual** views with variance columns.  
4. **Reconciliation** mart to FI.

## 6. Orchestration

```text
TASK_LOAD_SAP_BRONZE     (02:00 UTC daily, after SAP close)
    → TASK_BUILD_SILVER_DIMS
    → TASK_BUILD_FACT_COPA
    → TASK_BUILD_GOLD_AGG
    → TASK_RECON_FI_COPA
```

Use **Snowflake Tasks** with `AFTER` dependencies; alert on `TASK_HISTORY` failures.

## 7. Dynamic Tables (optional)

For `agg_margin_by_segment_period`:

```sql
CREATE DYNAMIC TABLE gold.agg_margin_by_segment_period
  TARGET_LAG = '4 hours'
  WAREHOUSE = analytics_wh
AS
SELECT ... FROM silver.fact_copa_line_item ...;
```

## 8. Consumption

| Layer | Tool |
|-------|------|
| Gold SQL | Tableau, Power BI, Sigma |
| Semantic | Cortex Analyst YAML on Gold |
| Self-service | Streamlit profitability explorer |

## 9. Disaster Recovery

- **Time Travel** on Gold schemas (7–90 days per policy).  
- Bronze retained in cloud storage stage for reprocessing.  
- Document operating concern rebuild if SAP re-org changes CE table structure.
