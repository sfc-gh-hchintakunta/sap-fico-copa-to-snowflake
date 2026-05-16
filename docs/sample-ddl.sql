-- SAP CO-PA Profitability — Snowflake DDL templates
-- Adjust database/schema names and column lists to your SAP implementation.

CREATE DATABASE IF NOT EXISTS FINANCE_DB;
CREATE SCHEMA IF NOT EXISTS FINANCE_DB.BRONZE;
CREATE SCHEMA IF NOT EXISTS FINANCE_DB.SILVER;
CREATE SCHEMA IF NOT EXISTS FINANCE_DB.GOLD;
CREATE SCHEMA IF NOT EXISTS FINANCE_DB.REF;

-- =============================================================================
-- REF: Value field dictionary (from SAP customizing)
-- =============================================================================
CREATE OR REPLACE TABLE FINANCE_DB.REF.dim_value_field (
  value_field_code   VARCHAR(20)  PRIMARY KEY,
  value_field_name   VARCHAR(100) NOT NULL,
  margin_layer       VARCHAR(30),   -- REVENUE, COGS, CM1, ALLOCATED, ...
  sign_convention    NUMBER(1,0) DEFAULT 1,
  is_statistical     BOOLEAN DEFAULT FALSE
);

-- =============================================================================
-- SILVER: Segment dimension
-- =============================================================================
CREATE OR REPLACE TABLE FINANCE_DB.SILVER.dim_segment (
  segment_sk         NUMBER AUTOINCREMENT PRIMARY KEY,
  profit_center      VARCHAR(10),
  segment_code       VARCHAR(40),
  segment_name       VARCHAR(200),
  division           VARCHAR(10),
  business_unit      VARCHAR(40),
  is_current         BOOLEAN DEFAULT TRUE,
  valid_from         DATE,
  valid_to           DATE DEFAULT '9999-12-31'::DATE
);

INSERT INTO FINANCE_DB.SILVER.dim_segment (segment_sk, segment_code, segment_name)
VALUES (0, 'UNKNOWN', 'Unknown / Not Assigned');

-- =============================================================================
-- SILVER: Customer dimension (excerpt)
-- =============================================================================
CREATE OR REPLACE TABLE FINANCE_DB.SILVER.dim_customer (
  customer_sk        NUMBER AUTOINCREMENT PRIMARY KEY,
  customer_id        VARCHAR(10) NOT NULL,
  customer_name      VARCHAR(200),
  customer_group     VARCHAR(10),
  country_code       VARCHAR(3),
  is_current         BOOLEAN DEFAULT TRUE,
  valid_from         DATE,
  valid_to           DATE DEFAULT '9999-12-31'::DATE
);

INSERT INTO FINANCE_DB.SILVER.dim_customer (customer_sk, customer_id, customer_name)
VALUES (0, '0000000000', 'Unknown Customer');

-- =============================================================================
-- SILVER: Product dimension (excerpt)
-- =============================================================================
CREATE OR REPLACE TABLE FINANCE_DB.SILVER.dim_product (
  product_sk         NUMBER AUTOINCREMENT PRIMARY KEY,
  product_id         VARCHAR(40) NOT NULL,
  product_name       VARCHAR(200),
  material_group     VARCHAR(10),
  product_family     VARCHAR(40),
  is_current         BOOLEAN DEFAULT TRUE,
  valid_from         DATE,
  valid_to           DATE DEFAULT '9999-12-31'::DATE
);

INSERT INTO FINANCE_DB.SILVER.dim_product (product_sk, product_id, product_name)
VALUES (0, 'UNKNOWN', 'Unknown Product');

-- =============================================================================
-- SILVER: Region dimension (excerpt)
-- =============================================================================
CREATE OR REPLACE TABLE FINANCE_DB.SILVER.dim_region (
  region_sk          NUMBER AUTOINCREMENT PRIMARY KEY,
  sales_org          VARCHAR(4),
  country_code       VARCHAR(3),
  sales_district     VARCHAR(6),
  theater            VARCHAR(20),
  region_name        VARCHAR(100),
  is_current         BOOLEAN DEFAULT TRUE
);

INSERT INTO FINANCE_DB.SILVER.dim_region (region_sk, region_name)
VALUES (0, 'Unknown Region');

-- =============================================================================
-- SILVER: CO-PA fact (post-unpivot)
-- =============================================================================
CREATE OR REPLACE TABLE FINANCE_DB.SILVER.fact_copa_line_item (
  copa_line_sk       NUMBER AUTOINCREMENT,
  operating_concern  VARCHAR(4) NOT NULL,
  copa_doc_number    VARCHAR(20),
  copa_line_number   NUMBER,
  fiscal_year        NUMBER(4) NOT NULL,
  fiscal_period      NUMBER(2) NOT NULL,
  posting_date       DATE,
  record_type        VARCHAR(10) NOT NULL,  -- ACTUAL | PLAN
  plan_version       VARCHAR(10),
  segment_sk         NUMBER NOT NULL DEFAULT 0,
  customer_sk        NUMBER NOT NULL DEFAULT 0,
  product_sk         NUMBER NOT NULL DEFAULT 0,
  region_sk          NUMBER NOT NULL DEFAULT 0,
  company_code       VARCHAR(4),
  value_field_code   VARCHAR(20) NOT NULL,
  amount_lc          NUMBER(38,2),
  amount_gc          NUMBER(38,2),
  quantity           NUMBER(18,3),
  currency_lc        VARCHAR(3),
  sap_source_table   VARCHAR(30),
  sap_load_ts        TIMESTAMP_NTZ,
  PRIMARY KEY (copa_line_sk)
)
CLUSTER BY (fiscal_year, fiscal_period, company_code);

-- =============================================================================
-- GOLD: Margin by segment and period
-- =============================================================================
CREATE OR REPLACE VIEW FINANCE_DB.GOLD.vw_margin_by_segment AS
SELECT
  f.fiscal_year,
  f.fiscal_period,
  s.segment_code,
  s.segment_name,
  SUM(CASE WHEN vf.margin_layer = 'REVENUE' THEN f.amount_gc ELSE 0 END) AS revenue_gc,
  SUM(CASE WHEN vf.margin_layer = 'COGS'     THEN f.amount_gc ELSE 0 END) AS cogs_gc,
  revenue_gc + cogs_gc AS gross_margin_gc  -- adjust sign_convention in logic
FROM FINANCE_DB.SILVER.fact_copa_line_item f
JOIN FINANCE_DB.SILVER.dim_segment s ON f.segment_sk = s.segment_sk
JOIN FINANCE_DB.REF.dim_value_field vf ON f.value_field_code = vf.value_field_code
WHERE f.record_type = 'ACTUAL'
  AND s.is_current
GROUP BY 1, 2, 3, 4;

-- =============================================================================
-- ROW ACCESS POLICY example (region / company)
-- =============================================================================
-- CREATE ROW ACCESS POLICY finance_region_rap AS (region_sk NUMBER) RETURNS BOOLEAN ->
--   EXISTS (
--     SELECT 1 FROM FINANCE_DB.REF.user_region_access a
--     WHERE a.user_name = CURRENT_USER()
--       AND a.region_sk = region_sk
--   );
-- ALTER TABLE FINANCE_DB.SILVER.fact_copa_line_item ADD ROW ACCESS POLICY finance_region_rap ON (region_sk);
