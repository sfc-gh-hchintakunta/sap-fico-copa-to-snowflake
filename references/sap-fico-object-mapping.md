# SAP FICO Object Mapping → Snowflake

Broader **FI / CO / CO-PA** objects supporting profitability by **Segment, Customer, Product, Region**.

---

## 1. Module Overview

| SAP Module | Focus | Snowflake schema (example) |
|------------|-------|---------------------------|
| **FI** | General Ledger, AP/AR | `finance.fi_*` |
| **CO** | Cost centers, internal orders | `finance.co_*` |
| **CO-PA** | Market segment profitability | `finance.copa_*` |
| **SD** | Sales orders (characteristic source) | `sales.sd_*` |

---

## 2. Object Mapping Table

| SAP Object | Type | Snowflake Target | Complexity |
|------------|------|------------------|------------|
| Operating concern | Config | Reference table `ref_operating_concern` | Low |
| CO-PA CE1* | Transaction | `bronze` → `fact_copa_line_item` | Medium |
| CO-PA CE2* | Plan | Same fact, `record_type=PLAN` | Medium |
| CO-PA CE3* | Segment DB | Dimension enrichment | Medium |
| CO-PA CE4* | Planning | `ref_copa_planning` | Low |
| Value fields | Config | `dim_value_field` | Low |
| Characteristics | Config | `ref_copa_characteristic` | Low |
| Customer master | Master | `dim_customer` | Low |
| Material master | Master | `dim_product` | Low |
| Profit center | Master | `dim_segment` | Low |
| ACDOCA | Journal | `fact_gl_line` (optional) | Medium |
| Cost center (CO) | Master | `dim_cost_center` | Low |
| Assessment cycle | Process | Snowpark job or SAP result only | High |
| KE30 report | UI | BI dashboard / SQL | High (rebuild) |
| COPA BW InfoCube | BW | Deprecate → Gold marts | Medium |

---

## 3. FI ↔ CO-PA Reconciliation Path

```
SAP FI (BKPF/BSEG or ACDOCA)
        │
        ├──► GL balances by account / period
        │
CO-PA (CE1*) ──► Profitability by Segment / Customer / Product / Region
        │
        └──► Reconcile: Revenue accounts ↔ CO-PA revenue value fields
```

Snowflake: single **reconciliation mart** `gold.recon_fi_copa` by `company_code`, `fiscal_period`, `account`, `value_field`.

---

## 4. Pipeline Objects

| SAP / middleware | Snowflake |
|------------------|-----------|
| SAP BW process chain | Snowflake Task DAG |
| SAP LT replication | Snowpipe / CDC stream |
| ODP extractor job | External task + `COPY INTO` |
| KE30 export | Replace with SQL on Gold |
| Fiori app | Streamlit / Power BI |

---

## 5. Security Mapping

| SAP Authorization | Snowflake |
|-------------------|-----------|
| `F_BKPF_BUK` (company code) | RAP on `company_code` |
| `K_BUKRS` | RAP |
| Sales org (`V_VBAK_VKO`) | RAP via `dim_region` |
| Profit center | RAP via `dim_segment` |
| Sensitive customer | Masking policy on name |

---

## 6. Naming: Database Layout

```
FINANCE_DB
├── BRONZE     -- raw SAP tables (CE1*, KNA1, …)
├── SILVER     -- dims + fact_copa_line_item
├── GOLD       -- agg_margin_by_* , recon marts
└── REF        -- customizing, value fields, FX rates
```
