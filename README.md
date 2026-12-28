# Retail Sales Exploratory Data Analysis & Customer Segmentation (MySQL + Power BI)

![Executive Overview Dashboard](images/dashboard_overview.png)

## Project Overview
An end-to-end retail data analytics project investigating **~60,000 sales transactions** across **18,484 customers** and **295 products** in **MySQL** and **Power BI**. The workflow progresses from foundational Exploratory Data Analysis (EDA) to window-function trend benchmarking, behavioral customer segmentation, and an interactive dark-mode executive dashboard.

## Key Business Findings
- **Extreme Category Concentration:** **Bikes** generate **$28.32M** of category-mapped revenue compared to **$0.70M** from Accessories and **$0.34M** from Clothing, highlighting heavy revenue dependency on a single product line.
- **Sustained Growth & Q4 Seasonality:** Monthly revenue climbed steadily from early 2011 through December 2013, reaching **$29.4M** across **27,659 distinct orders** (**60,423 units sold**, **$1.1K** average order value).
- **Customer Behavioral Tiers:** Segmenting customers by purchase lifespan and total spend identified **1,617 VIP customers** (12+ months history and >$5,000 spend), **2,039 Regular customers**, and **14,828 New customers**, pointing to a strong retention opportunity to convert New buyers into repeat tiers.
- **Top Revenue Drivers:** High-ticket **Mountain-200** bike models lead overall product performance, topped by *Mountain-200 Black-46* (**$1,373,454** revenue at **$2,215.25** average selling price).

## Repository Structure
- `sql/01_retail_sales_eda.sql` — Database profiling, null/empty-string date cleanup, dimension exploration, distinct KPI checks, and top/bottom product & customer rankings.
- `sql/02_advanced_analytics.sql` — Monthly/yearly time-series analysis, YTD running totals, `LAG()` YoY product benchmarking, part-to-whole category shares, behavioral segmentation, and reusable `report_customers` & `report_products` views.
- `data/` — Cleaned dimension, fact, and reporting view CSV exports (`dim_customers.csv`, `dim_products.csv`, `fact_sales.csv`, `report_customers.csv`, `report_products.csv`).
- `retail_sales_dashboard.pbix` — Star-schema Power BI data model with custom DAX measures and executive dashboard.
- `images/dashboard_overview.png` — Dashboard preview screenshot.

## Tools & Skills Used
- **SQL (MySQL 8.0+):** Joins, CTEs, Window Functions (`SUM() OVER`, `LAG()`, `ROW_NUMBER()`), `CASE WHEN` segmentation, `TIMESTAMPDIFF`, and SQL Views.
- **Power BI & DAX:** Star-schema modeling, Power Query cleaning, custom DAX measures (`DISTINCTCOUNT`, `DIVIDE`), and dark-mode executive dashboard design.
