# SAP FICO / CO-PA → Snowflake: Profitability Solution Guide

Solution guide and Cursor Agent Skill for migrating **SAP Controlling Profitability Analysis (CO-PA)** and **FICO** profitability reporting to Snowflake — analyzed across **Segment**, **Customer**, **Product**, and **Region**, powered by **COPA (CO-PA) tables**.

## Use Case

Enable multi-dimensional profitability analytics in Snowflake that replace or augment SAP CO-PA reporting:

| Dimension | Typical SAP source | Snowflake role |
|-----------|-------------------|----------------|
| **Segment** | Operating concern, profit center, business segment (WW* / PRCTR) | `dim_segment` |
| **Customer** | `KNDNR`, sold-to / ship-to, customer hierarchy | `dim_customer` |
| **Product** | `ARTNR`, material, product hierarchy | `dim_product` |
| **Region** | Sales org, country, sales district, geo hierarchy | `dim_region` |
| **Measures** | CO-PA value fields (revenue, COGS, margin, quantities) | `fact_copa` |

## Repository Structure

```
sap-fico-copa-to-snowflake/
├── SOLUTION_GUIDE.md              # Start here — end-to-end solution design
├── SKILL.md                       # Agent skill (Cursor / Cortex)
├── references/
│   ├── copa-table-mapping.md      # CE1*, CE2*, CE3*, CE4*, ACDOCA, master data
│   ├── dimensional-model.md       # Star schema, conformed dimensions, aggregates
│   └── sap-fico-object-mapping.md # FICO objects → Snowflake equivalents
├── docs/
│   ├── architecture.md            # Medallion, pipelines, allocation engine
│   ├── migration-checklist.md     # Phased cutover checklist
│   └── sample-ddl.sql             # Snowflake DDL templates
└── examples/
    └── profitability-queries.sql  # Sample margin / drill-down SQL
```

## Quick Start

### Read the solution guide

Open [SOLUTION_GUIDE.md](SOLUTION_GUIDE.md) for architecture, COPA table inventory, and migration phases.

### Install as Cursor skill

```bash
cp -r sap-fico-copa-to-snowflake ~/.cursor/skills/sap-fico-copa-to-snowflake
```

Example prompt:

> Using sap-fico-copa-to-snowflake, design the Snowflake star schema for CO-PA profitability by segment, customer, product, and region.

## Key SAP Objects Covered

- **CO-PA line items**: `CE1*` (actual), `CE2*` (plan), `CE3*` (segment database)
- **Characteristic derivation**: `CE4*`
- **Universal Journal** (S/4): `ACDOCA` (CO-PA-relevant postings)
- **Master data**: Customer (`KNA1`/`KNVV`), Material (`MARA`/`MVKE`), Profit Center, Segment
- **Value fields**: Revenue, sales deductions, COGS, variable/fixed costs, contribution margin

## Snowflake Target Patterns

- Medallion lakehouse (Bronze SAP replica → Silver conformed → Gold profitability marts)
- `fact_copa_line_item` + role-playing dimensions
- Pre-aggregated Dynamic Tables for dashboard SLAs
- Row Access Policies by region / company code
- Cortex Analyst semantic model for natural-language profitability questions

## Related Work

Pairs with general SAP extraction tools (ODP, SLT, Fivetran SAP, SNP, etc.) and complements the [BigQuery → Snowflake](../bigquery-to-snowflake) skill for non-SAP sources.

## Author

Harish Chintakunta ([@sfc-gh-hchintakunta](https://github.com/sfc-gh-hchintakunta))

## License

MIT
