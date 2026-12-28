/* =====================================================================
   Project : Retail Sales Advanced Analytics & Reporting Views
   Database: retail_sales_eda (MySQL 8.0+)
   Tables  : dim_customers, dim_products, fact_sales
   ===================================================================== */

USE retail_sales_eda;

/* ---------------------------------------------------------------------
   1. CHANGES OVER TIME ANALYSIS
   Track yearly and monthly trends in revenue, customers, and volume.
   --------------------------------------------------------------------- */
-- Yearly performance overview
SELECT
    YEAR(order_date) AS order_year,
    SUM(sales_amount) AS total_sales,
    COUNT(DISTINCT customer_key) AS total_customers,
    SUM(quantity) AS total_quantity
FROM fact_sales
WHERE order_date IS NOT NULL
GROUP BY YEAR(order_date)
ORDER BY order_year;

-- Monthly seasonality across all years
SELECT
    MONTH(order_date) AS order_month,
    DATE_FORMAT(order_date, '%b') AS month_name,
    SUM(sales_amount) AS total_sales,
    COUNT(DISTINCT customer_key) AS total_customers,
    SUM(quantity) AS total_quantity
FROM fact_sales
WHERE order_date IS NOT NULL
GROUP BY MONTH(order_date), DATE_FORMAT(order_date, '%b')
ORDER BY order_month;

-- Year-Month trend (MySQL equivalent of DATETRUNC('month', order_date))
SELECT
    DATE_FORMAT(order_date, '%Y-%m-01') AS order_month_start,
    SUM(sales_amount) AS total_sales,
    COUNT(DISTINCT customer_key) AS total_customers,
    SUM(quantity) AS total_quantity
FROM fact_sales
WHERE order_date IS NOT NULL
GROUP BY DATE_FORMAT(order_date, '%Y-%m-01')
ORDER BY order_month_start;

/* ---------------------------------------------------------------------
   2. CUMULATIVE ANALYSIS
   Calculate running total sales (resetting each year) and moving avg price.
   --------------------------------------------------------------------- */
SELECT
    order_month_start,
    total_sales,
    SUM(total_sales) OVER (
        PARTITION BY YEAR(order_month_start)
        ORDER BY order_month_start
    ) AS running_total_sales_ytd,
    ROUND(AVG(avg_price) OVER (
        ORDER BY order_month_start
    ), 2) AS moving_avg_price
FROM (
    SELECT
        DATE_FORMAT(order_date, '%Y-%m-01') AS order_month_start,
        SUM(sales_amount) AS total_sales,
        AVG(price) AS avg_price
    FROM fact_sales
    WHERE order_date IS NOT NULL
    GROUP BY DATE_FORMAT(order_date, '%Y-%m-01')
) monthly_summary
ORDER BY order_month_start;

/* ---------------------------------------------------------------------
   3. PERFORMANCE ANALYSIS (YEAR-OVER-YEAR & BENCHMARKING)
   Compare each product's yearly sales against its historical average
   and its previous year's sales using window functions.
   --------------------------------------------------------------------- */
WITH yearly_product_sales AS (
    SELECT
        YEAR(f.order_date) AS order_year,
        p.product_name,
        SUM(f.sales_amount) AS current_sales
    FROM fact_sales f
    LEFT JOIN dim_products p
        ON f.product_key = p.product_key
    WHERE f.order_date IS NOT NULL
    GROUP BY YEAR(f.order_date), p.product_name
)
SELECT
    order_year,
    product_name,
    current_sales,
    ROUND(AVG(current_sales) OVER (PARTITION BY product_name), 2) AS avg_sales,
    ROUND(current_sales - AVG(current_sales) OVER (PARTITION BY product_name), 2) AS diff_from_avg,
    CASE
        WHEN current_sales - AVG(current_sales) OVER (PARTITION BY product_name) > 0 THEN 'Above Avg'
        WHEN current_sales - AVG(current_sales) OVER (PARTITION BY product_name) < 0 THEN 'Below Avg'
        ELSE 'Avg'
    END AS avg_change,
    LAG(current_sales) OVER (PARTITION BY product_name ORDER BY order_year) AS py_sales,
    current_sales - LAG(current_sales) OVER (PARTITION BY product_name ORDER BY order_year) AS diff_from_py,
    CASE
        WHEN current_sales - LAG(current_sales) OVER (PARTITION BY product_name ORDER BY order_year) > 0 THEN 'Increase'
        WHEN current_sales - LAG(current_sales) OVER (PARTITION BY product_name ORDER BY order_year) < 0 THEN 'Decrease'
        ELSE 'No Change'
    END AS py_change
FROM yearly_product_sales
ORDER BY product_name, order_year;

/* ---------------------------------------------------------------------
   4. PART-TO-WHOLE ANALYSIS
   Measure each category's percentage contribution to overall revenue.
   --------------------------------------------------------------------- */
WITH category_sales AS (
    SELECT
        COALESCE(p.category, 'Unassigned') AS category,
        SUM(f.sales_amount) AS total_sales
    FROM fact_sales f
    LEFT JOIN dim_products p
        ON f.product_key = p.product_key
    GROUP BY COALESCE(p.category, 'Unassigned')
)
SELECT
    category,
    total_sales,
    SUM(total_sales) OVER () AS overall_sales,
    ROUND((CAST(total_sales AS DECIMAL(18, 2)) / SUM(total_sales) OVER ()) * 100, 2) AS pct_of_total
FROM category_sales
ORDER BY total_sales DESC;

/* ---------------------------------------------------------------------
   5. DATA SEGMENTATION
   Group products by cost tiers and customers by lifespan + spending behavior.
   --------------------------------------------------------------------- */
-- 5A. Product cost segmentation
WITH product_segments AS (
    SELECT
        product_key,
        product_name,
        cost,
        CASE
            WHEN cost < 100 THEN 'Below 100'
            WHEN cost BETWEEN 100 AND 500 THEN '100-500'
            WHEN cost BETWEEN 501 AND 1000 THEN '501-1000'
            ELSE 'Above 1000'
        END AS cost_range
    FROM dim_products
)
SELECT
    cost_range,
    COUNT(product_key) AS total_products
FROM product_segments
GROUP BY cost_range
ORDER BY total_products DESC;

-- 5B. Customer behavioral segmentation (VIP / Regular / New)
WITH customer_spending AS (
    SELECT
        c.customer_key,
        SUM(f.sales_amount) AS total_spending,
        MIN(f.order_date) AS first_order,
        MAX(f.order_date) AS last_order,
        TIMESTAMPDIFF(MONTH, MIN(f.order_date), MAX(f.order_date)) AS lifespan
    FROM fact_sales f
    LEFT JOIN dim_customers c
        ON f.customer_key = c.customer_key
    WHERE f.order_date IS NOT NULL
    GROUP BY c.customer_key
)
SELECT
    customer_segment,
    COUNT(customer_key) AS total_customers
FROM (
    SELECT
        customer_key,
        CASE
            WHEN lifespan >= 12 AND total_spending > 5000 THEN 'VIP'
            WHEN lifespan >= 12 AND total_spending <= 5000 THEN 'Regular'
            ELSE 'New'
        END AS customer_segment
    FROM customer_spending
) segmented_customers
GROUP BY customer_segment
ORDER BY total_customers DESC;

/* ---------------------------------------------------------------------
   6. CUSTOMER REPORT VIEW (report_customers)
   Consolidates customer demographics, segments, and RFM-style KPIs.
   --------------------------------------------------------------------- */
CREATE OR REPLACE VIEW report_customers AS
WITH base_query AS (
    SELECT
        f.order_number,
        f.product_key,
        f.order_date,
        f.sales_amount,
        f.quantity,
        c.customer_key,
        c.customer_number,
        CONCAT(c.first_name, ' ', c.last_name) AS customer_name,
        TIMESTAMPDIFF(YEAR, c.birthdate, CURDATE()) AS age
    FROM fact_sales f
    LEFT JOIN dim_customers c
        ON f.customer_key = c.customer_key
    WHERE f.order_date IS NOT NULL
),
customer_aggregation AS (
    SELECT
        customer_key,
        customer_number,
        customer_name,
        age,
        COUNT(DISTINCT order_number) AS total_orders,
        SUM(sales_amount) AS total_sales,
        SUM(quantity) AS total_quantity,
        COUNT(DISTINCT product_key) AS total_products,
        MAX(order_date) AS last_order_date,
        TIMESTAMPDIFF(MONTH, MIN(order_date), MAX(order_date)) AS lifespan
    FROM base_query
    GROUP BY customer_key, customer_number, customer_name, age
)
SELECT
    customer_key,
    customer_number,
    customer_name,
    age,
    CASE
        WHEN age IS NULL THEN 'Unknown'
        WHEN age < 20 THEN 'Under 20'
        WHEN age BETWEEN 20 AND 29 THEN '20-29'
        WHEN age BETWEEN 30 AND 39 THEN '30-39'
        WHEN age BETWEEN 40 AND 49 THEN '40-49'
        ELSE '50 and above'
    END AS age_group,
    CASE
        WHEN lifespan >= 12 AND total_sales > 5000 THEN 'VIP'
        WHEN lifespan >= 12 AND total_sales <= 5000 THEN 'Regular'
        ELSE 'New'
    END AS customer_segment,
    last_order_date,
    TIMESTAMPDIFF(MONTH, last_order_date, CURDATE()) AS recency_months,
    total_orders,
    total_sales,
    total_quantity,
    total_products,
    lifespan,
    -- Average Order Value (AOV)
    CASE
        WHEN total_orders = 0 THEN 0
        ELSE ROUND(total_sales / total_orders, 2)
    END AS avg_order_value,
    -- Average Monthly Spend
    CASE
        WHEN lifespan = 0 THEN total_sales
        ELSE ROUND(total_sales / lifespan, 2)
    END AS avg_monthly_spend
FROM customer_aggregation;

-- Quick test of customer report view
SELECT * FROM report_customers LIMIT 10;

/* ---------------------------------------------------------------------
   7. PRODUCT REPORT VIEW (report_products)
   Consolidates product attributes, revenue tiers, and performance KPIs.
   --------------------------------------------------------------------- */
CREATE OR REPLACE VIEW report_products AS
WITH base_query AS (
    SELECT
        f.order_number,
        f.order_date,
        f.customer_key,
        f.sales_amount,
        f.quantity,
        p.product_key,
        p.product_name,
        COALESCE(p.category, 'Unassigned') AS category,
        COALESCE(p.subcategory, 'Unassigned') AS subcategory,
        p.cost
    FROM fact_sales f
    LEFT JOIN dim_products p
        ON f.product_key = p.product_key
    WHERE f.order_date IS NOT NULL
),
product_aggregations AS (
    SELECT
        product_key,
        product_name,
        category,
        subcategory,
        cost,
TIMESTAMPDIFF(MONTH, MIN(order_date), MAX(order_date)) AS lifespan,
MAX(order_date) AS last_sale_date,
COUNT(DISTINCT order_number) AS total_orders,
COUNT(DISTINCT customer_key) AS total_customers,
SUM(sales_amount) AS total_sales,
SUM(quantity) AS total_quantity,
ROUND(AVG(CAST(sales_amount AS DECIMAL(18, 2)) / NULLIF(quantity, 0)), 2) AS avg_selling_price
FROM base_query
GROUP BY product_key, product_name, category, subcategory, cost
)
SELECT
product_key,
product_name,
category,
subcategory,
cost,
last_sale_date,
TIMESTAMPDIFF(MONTH, last_sale_date, CURDATE()) AS recency_in_months,
CASE
WHEN total_sales > 50000 THEN 'High-Performer'
WHEN total_sales >= 10000 THEN 'Mid-Range'
ELSE 'Low-Performer'
END AS product_segment,
lifespan,
total_orders,
total_sales,
total_quantity,
total_customers,
avg_selling_price,
-- Average Order Revenue (AOR)
CASE
WHEN total_orders = 0 THEN 0
ELSE ROUND(total_sales / total_orders, 2)
END AS avg_order_revenue,
-- Average Monthly Revenue
CASE
WHEN lifespan = 0 THEN total_sales
ELSE ROUND(total_sales / lifespan, 2)
END AS avg_monthly_revenue
FROM product_aggregations;


-- Quick test of product report view
SELECT * FROM report_products LIMIT 10;