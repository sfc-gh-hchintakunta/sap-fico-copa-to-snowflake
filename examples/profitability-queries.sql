-- Profitability analytics: Segment, Customer, Product, Region
-- Requires Silver/Gold objects from docs/sample-ddl.sql

-- =============================================================================
-- 1. Contribution margin by SEGMENT (current fiscal year)
-- =============================================================================
SELECT
  s.segment_name,
  f.fiscal_period,
  SUM(CASE WHEN vf.margin_layer = 'REVENUE' THEN f.amount_gc END) AS revenue_gc,
  SUM(CASE WHEN vf.margin_layer = 'COGS'     THEN f.amount_gc END) AS cogs_gc,
  revenue_gc - ABS(cogs_gc) AS gross_margin_gc
FROM FINANCE_DB.SILVER.fact_copa_line_item f
JOIN FINANCE_DB.SILVER.dim_segment s ON f.segment_sk = s.segment_sk AND s.is_current
JOIN FINANCE_DB.REF.dim_value_field vf ON f.value_field_code = vf.value_field_code
WHERE f.record_type = 'ACTUAL'
  AND f.fiscal_year = YEAR(CURRENT_DATE())
GROUP BY 1, 2
ORDER BY 1, 2;

-- =============================================================================
-- 2. Top 20 CUSTOMERS by net margin (YTD)
-- =============================================================================
SELECT
  c.customer_id,
  c.customer_name,
  SUM(CASE WHEN vf.margin_layer IN ('REVENUE','COGS') THEN f.amount_gc * vf.sign_convention END) AS net_margin_gc
FROM FINANCE_DB.SILVER.fact_copa_line_item f
JOIN FINANCE_DB.SILVER.dim_customer c ON f.customer_sk = c.customer_sk AND c.is_current
JOIN FINANCE_DB.REF.dim_value_field vf ON f.value_field_code = vf.value_field_code
WHERE f.record_type = 'ACTUAL'
  AND f.fiscal_year = YEAR(CURRENT_DATE())
GROUP BY 1, 2
ORDER BY net_margin_gc DESC
LIMIT 20;

-- =============================================================================
-- 3. PRODUCT family margin trend (last 8 periods)
-- =============================================================================
SELECT
  p.product_family,
  f.fiscal_year,
  f.fiscal_period,
  SUM(CASE WHEN vf.margin_layer = 'REVENUE' THEN f.amount_gc END) AS revenue_gc,
  SUM(CASE WHEN vf.margin_layer = 'COGS'     THEN f.amount_gc END) AS cogs_gc
FROM FINANCE_DB.SILVER.fact_copa_line_item f
JOIN FINANCE_DB.SILVER.dim_product p ON f.product_sk = p.product_sk AND p.is_current
JOIN FINANCE_DB.REF.dim_value_field vf ON f.value_field_code = vf.value_field_code
WHERE f.record_type = 'ACTUAL'
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;

-- =============================================================================
-- 4. REGION theater performance vs plan
-- =============================================================================
SELECT
  r.theater,
  f.record_type,
  f.fiscal_period,
  SUM(CASE WHEN vf.margin_layer = 'REVENUE' THEN f.amount_gc END) AS revenue_gc
FROM FINANCE_DB.SILVER.fact_copa_line_item f
JOIN FINANCE_DB.SILVER.dim_region r ON f.region_sk = r.region_sk
JOIN FINANCE_DB.REF.dim_value_field vf ON f.value_field_code = vf.value_field_code
WHERE f.fiscal_year = YEAR(CURRENT_DATE())
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;

-- =============================================================================
-- 5. Four-dimension drill-down (sample)
-- =============================================================================
SELECT
  s.segment_code,
  c.customer_id,
  p.product_id,
  r.theater,
  f.fiscal_period,
  SUM(f.amount_gc) AS total_gc
FROM FINANCE_DB.SILVER.fact_copa_line_item f
JOIN FINANCE_DB.SILVER.dim_segment  s ON f.segment_sk  = s.segment_sk
JOIN FINANCE_DB.SILVER.dim_customer c ON f.customer_sk = c.customer_sk
JOIN FINANCE_DB.SILVER.dim_product  p ON f.product_sk  = p.product_sk
JOIN FINANCE_DB.SILVER.dim_region   r ON f.region_sk   = r.region_sk
WHERE f.record_type = 'ACTUAL'
  AND f.value_field_code IN ('VV001', 'VV010')  -- revenue + COGS example
GROUP BY 1, 2, 3, 4, 5;
