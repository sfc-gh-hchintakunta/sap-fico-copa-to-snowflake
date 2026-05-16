# SAP CO-PA → Snowflake Migration Checklist

## Phase 1 — Discover

- [ ] Document SAP version (ECC / S/4) and CO-PA type (account vs costing)
- [ ] List operating concern(s) and `CE1*` / `CE2*` table names
- [ ] Map characteristics → Segment, Customer, Product, Region
- [ ] Export value field catalog (KEA0 / customizing)
- [ ] Capture KE30 / standard report layouts (metrics + filters)
- [ ] Identify plan versions and fiscal year variants
- [ ] Choose extraction tool (ODP, SLT, ETL vendor)

## Phase 2 — Bronze

- [ ] Create `FINANCE_DB.BRONZE` schema
- [ ] Load `CE1*`, `CE2*`, `CE3*`, `CE4*` (as applicable)
- [ ] Load `KNA1`, `MARA`, `CEPC`, region / sales tables
- [ ] Load `ACDOCA` (S/4) for reconciliation
- [ ] Validate row counts vs SAP (`R/3` table count transaction)

## Phase 3 — Silver

- [ ] Build `dim_segment`, `dim_customer`, `dim_product`, `dim_region`, `dim_time`
- [ ] Build `dim_value_field` from customizing
- [ ] Implement unpivot → `fact_copa_line_item`
- [ ] FX conversion to group currency
- [ ] DQ: orphan customer / product keys

## Phase 4 — Gold

- [ ] `agg_margin_by_segment_period`
- [ ] `agg_margin_by_customer_period`
- [ ] `agg_margin_by_product_period`
- [ ] `agg_margin_by_region_period`
- [ ] Plan vs actual view
- [ ] `recon_fi_copa` mart

## Phase 5 — Security

- [ ] Snowflake roles mapped from SAP auth groups
- [ ] Row Access Policies (company code, region)
- [ ] Masking on sensitive customer attributes

## Phase 6 — Consumption

- [ ] Dashboards: segment / customer / product / region tabs
- [ ] Cortex Analyst semantic model (optional)
- [ ] User acceptance vs KE30 samples

## Phase 7 — Cutover

- [ ] Parallel run (2+ closing periods)
- [ ] Sign-off from Finance / Controlling
- [ ] Decommission plan for SAP BW COPA cubes (if any)
