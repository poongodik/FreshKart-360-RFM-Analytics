use Freshkart_db;

SELECT 'customers'    AS tbl, COUNT(*) AS row_count FROM customers      -- expect 5200
UNION ALL SELECT 'products',     COUNT(*) FROM products                 -- expect 68
UNION ALL SELECT 'transactions', COUNT(*) FROM transactions;            -- expect 97429 (97550 loaded - 121 duplicates)

SELECT ROUND(SUM(Quantity * UnitPrice), 2) AS total_revenue,            -- expect 29874511.90
       COUNT(DISTINCT InvoiceNo)           AS distinct_orders,          -- expect 24529 (no invoice is lost)
       COUNT(DISTINCT CustomerID)          AS buying_customers,         -- expect 5187
       MIN(InvoiceDate)                    AS first_sale,               -- expect 2024-04-01 ...
       MAX(InvoiceDate)                    AS last_sale                 -- expect 2025-03-30 ...
FROM transactions;


SELECT ROUND(SUM(Quantity * UnitPrice), 2) AS total_revenue
FROM transactions;

SELECT COUNT(DISTINCT InvoiceNo) AS distinct_orders
FROM transactions; 

-- Q1 (INNER JOIN) ------------------------------------------------
-- Business question: What does the complete sales picture look like,
-- with customer and product detail attached to every line item?
-- INNER JOIN is right here because every cleaned transaction has a
-- valid customer and product (enforced by the foreign keys).


-- INNER JOIN — Full sales fact view ---

SELECT
    t.InvoiceNo,
    t.InvoiceDate,
    c.CustomerID,
    c.CustomerName,
    c.City,
    p.ProductID,
    p.ProductName,
    p.Category,
    t.Quantity,
    t.UnitPrice,
    ROUND(t.Quantity * t.UnitPrice, 2) AS LineTotal
FROM transactions t
INNER JOIN customers c ON t.CustomerID = c.CustomerID
INNER JOIN products  p ON t.ProductID  = p.ProductID
ORDER BY t.InvoiceDate;

-- Q2 (LEFT JOIN) -------------------------------------------------
-- Business question: Which registered customers have never bought
-- anything in the year (sign-ups that never converted)?
-- LEFT JOIN keeps every customer; those with no matching transaction
-- come back with NULL on the transaction side, which we filter for.


SELECT c.CustomerID, c.CustomerName, c.City, c.SignupDate
FROM customers c
LEFT JOIN transactions t ON t.CustomerID = c.CustomerID
WHERE t.CustomerID IS NULL
ORDER BY c.SignupDate DESC;

-- Q3 (SELF JOIN) -------------------------------------------------
-- Business question: Which customers shopped in BOTH festive windows
-- (Diwali 18-Oct to 5-Nov-2024 and Pongal 10-Jan to 16-Jan-2025)?
-- The transactions table is joined to itself: alias a = Diwali purchase,
-- alias b = Pongal purchase by the same customer. DISTINCT is needed
-- because a customer with several Diwali and Pongal lines matches many pairs.

SELECT DISTINCT
    a.CustomerID,
    c.CustomerName,
    c.City
FROM transactions a
JOIN transactions b
    ON a.CustomerID = b.CustomerID
    AND a.InvoiceDate BETWEEN '2024-10-18' AND '2024-11-05 23:59:59'   -- Diwali window
    AND b.InvoiceDate BETWEEN '2025-01-10' AND '2025-01-16 23:59:59'   -- Pongal window
JOIN customers c ON a.CustomerID = c.CustomerID
ORDER BY a.CustomerID;

SELECT
    COUNT(DISTINCT CASE WHEN InvoiceDate BETWEEN '2024-10-18' AND '2024-11-05 23:59:59'
                         THEN CustomerID END) AS diwali_buyers,
    COUNT(DISTINCT CASE WHEN InvoiceDate BETWEEN '2025-01-10' AND '2025-01-16 23:59:59'
                         THEN CustomerID END) AS pongal_buyers
FROM transactions;

SELECT COUNT(*) AS bought_in_both
FROM (
    SELECT CustomerID
    FROM transactions
    GROUP BY CustomerID
    HAVING SUM(InvoiceDate >= '2024-10-18' AND InvoiceDate < '2024-11-06') > 0
       AND SUM(InvoiceDate >= '2025-01-10' AND InvoiceDate < '2025-01-17') > 0
) x;


-- Q4 (GROUP BY) --------------------------------------------------
-- Business question: How much revenue and how many orders does each city generate?
-- Orders = COUNT(DISTINCT InvoiceNo): an invoice has several lines, so a plain
-- COUNT(*) would count line items, not orders.

SELECT 
    c.City,
    SUM(t.Quantity * t.UnitPrice) AS TotalRevenue,
    COUNT(DISTINCT t.InvoiceNo) AS OrderCount,
    ROUND(SUM(t.Quantity * t.UnitPrice) / COUNT(DISTINCT t.InvoiceNo),2) AS AvgBillValue
FROM customers c
JOIN transactions t ON c.CustomerID = t.CustomerID
GROUP BY c.City
ORDER BY TotalRevenue DESC;

-----------

/* SELECT 
    c.CustomerID,
    c.CustomerName,
    COUNT(DISTINCT t.InvoiceNo) AS TotalOrders,
    SUM(t.Quantity * t.UnitPrice) AS TotalSpent    
FROM customers c
JOIN transactions t ON c.CustomerID = t.CustomerID
GROUP BY c.CustomerID, c.CustomerName
/* 
  WHY HAVING INSTEAD OF WHERE:
  The database must count all unique invoices per customer first. 
  Because 'COUNT(DISTINCT t.InvoiceNo)' is an aggregate calculation, 
  we cannot use it inside a WHERE clause. We must use HAVING to drop 
  customers who fall short of the 10-order threshold.

HAVING COUNT(DISTINCT t.InvoiceNo) >= 10
ORDER BY TotalOrders DESC; -- */ 
	
-- Q5 (GROUP BY) --------------------------------------------------
-- Business question: Which product categories drive revenue, and what share of the total?


SELECT 
    p.Category,
    SUM(t.Quantity * t.UnitPrice) AS TotalRevenue,
    ROUND(100 * SUM(t.Quantity * t.UnitPrice) / SUM(SUM(t.Quantity * t.UnitPrice)) OVER (), 1) AS RevenueSharePct
FROM products p
JOIN transactions t ON p.ProductID = t.ProductID
GROUP BY p.Category
ORDER BY TotalRevenue DESC;

-- Q6 (GROUP BY + HAVING) -----------------------------------------
-- Business question: Which cities have an average bill value above Rs 800?
-- WHY HAVING AND NOT WHERE: WHERE filters individual rows BEFORE grouping, so it
-- cannot see an aggregate such as an average. HAVING filters the groups AFTER
-- GROUP BY has computed the aggregates.


SELECT 
       c.City,
       ROUND(SUM(t.Quantity * t.UnitPrice) / COUNT(DISTINCT t.InvoiceNo),2) AS AvgBillValue
FROM customers c
JOIN transactions t ON c.CustomerID = t.CustomerID
GROUP BY c.City
HAVING (SUM(t.Quantity * t.UnitPrice) / COUNT(DISTINCT t.InvoiceNo)) > 800
ORDER BY AvgBillValue DESC;

-- Q6b: same query with a tighter threshold, to show HAVING actually filtering
-- (all three cities clear Rs 800; only two clear Rs 1,220).


SELECT 
       c.City,
       ROUND(SUM(t.Quantity * t.UnitPrice) / COUNT(DISTINCT t.InvoiceNo),2) AS AvgBillValue
FROM customers c
JOIN transactions t ON c.CustomerID = t.CustomerID
GROUP BY c.City
HAVING (SUM(t.Quantity * t.UnitPrice) / COUNT(DISTINCT t.InvoiceNo)) > 1220
ORDER BY AvgBillValue DESC;

-- Q7 (GROUP BY + HAVING) -----------------------------------------
-- Business question: Who are the loyal repeat shoppers (10 or more distinct orders)?
-- HAVING is required because the condition is on COUNT(DISTINCT InvoiceNo),
-- an aggregate that does not exist at the row level where WHERE operates.


SELECT 
       c.CustomerID,c.CustomerName,c.City, 
       COUNT(DISTINCT InvoiceNo)  AS orders,
       ROUND(SUM(t.Quantity * t.UnitPrice), 2) AS total_revenue
FROM transactions t
INNER JOIN customers c ON c.CustomerID = t.CustomerID
INNER JOIN products  p ON p.ProductID  = t.ProductID
GROUP BY CustomerID, CustomerName, City
HAVING COUNT(DISTINCT InvoiceNo) >= 10
ORDER BY orders DESC, total_revenue DESC;

-- Q8 (CASE: spend bands) -----------------------------------------
-- Business question: How are customers distributed across Low / Medium / High / Premium
-- spend bands, and how much revenue does each band hold?
-- Thresholds (Rs): Low < 3,000; Medium 3,000-9,999; High 10,000-24,999; Premium >= 25,000.


WITH customer_spend AS (
    SELECT CustomerID, SUM(Quantity * UnitPrice) AS total_spend
    FROM transactions
    GROUP BY CustomerID
)
SELECT CASE
           WHEN total_spend >= 25000 THEN '4-Premium'
           WHEN total_spend >= 10000 THEN '3-High'
           WHEN total_spend >= 3000  THEN '2-Medium'
           ELSE                           '1-Low'
       END                          AS spend_band,
       COUNT(*)                     AS customers,
       ROUND(SUM(total_spend), 2)   AS band_revenue,
       ROUND(100 * SUM(total_spend) / SUM(SUM(total_spend)) OVER (), 1) AS revenue_share_pct
FROM customer_spend
GROUP BY spend_band
ORDER BY spend_band;

-- Q9 (CASE: pivot) -----------------------------------------------
-- Business question: How does revenue move month by month inside each category?
-- Conditional aggregation SUM(CASE WHEN ...) turns category rows into columns.


WITH sales AS (
    SELECT t.InvoiceNo, t.InvoiceDate,
           c.CustomerID, c.CustomerName, c.City,
           p.ProductID, p.ProductName, p.Category,
           t.Quantity, t.UnitPrice,
           ROUND(t.Quantity * t.UnitPrice, 2) AS LineTotal
    FROM transactions t
    INNER JOIN customers c ON c.CustomerID = t.CustomerID
    INNER JOIN products  p ON p.ProductID  = t.ProductID
)
SELECT DATE_FORMAT(InvoiceDate, '%Y-%m') AS month,
       ROUND(SUM(CASE WHEN Category = 'Staples'       THEN LineTotal END), 0) AS Staples,
       ROUND(SUM(CASE WHEN Category = 'Dairy'         THEN LineTotal END), 0) AS Dairy,
       ROUND(SUM(CASE WHEN Category = 'Beverages'     THEN LineTotal END), 0) AS Beverages,
       ROUND(SUM(CASE WHEN Category = 'Snacks'        THEN LineTotal END), 0) AS Snacks,
       ROUND(SUM(CASE WHEN Category = 'Personal Care' THEN LineTotal END), 0) AS Personal_Care,
       ROUND(SUM(CASE WHEN Category = 'Household'     THEN LineTotal END), 0) AS Household,
       ROUND(SUM(CASE WHEN Category = 'Fresh Produce' THEN LineTotal END), 0) AS Fresh_Produce,
       ROUND(SUM(LineTotal), 0)                                              AS Total
FROM sales
GROUP BY DATE_FORMAT(InvoiceDate, '%Y-%m')
ORDER BY month;

-- Q10 (CASE on DAYOFWEEK) ----------------------------------------
-- Business question: Do weekends sell differently from weekdays?
-- DAYOFWEEK() returns 1 = Sunday ... 7 = Saturday, so weekend = (1, 7).

WITH sales AS (
    SELECT t.InvoiceNo, t.InvoiceDate,
           c.CustomerID, c.CustomerName, c.City,
           p.ProductID, p.ProductName, p.Category,
           t.Quantity, t.UnitPrice,
           ROUND(t.Quantity * t.UnitPrice, 2) AS LineTotal
    FROM transactions t
    INNER JOIN customers c ON c.CustomerID = t.CustomerID
    INNER JOIN products  p ON p.ProductID  = t.ProductID
)
SELECT CASE WHEN DAYOFWEEK(InvoiceDate) IN (1, 7) THEN 'Weekend' ELSE 'Weekday' END AS day_type,
       ROUND(SUM(LineTotal), 2)                                  AS revenue,
       COUNT(DISTINCT InvoiceNo)                                 AS orders,
       ROUND(SUM(LineTotal) / COUNT(DISTINCT InvoiceNo), 2)      AS avg_bill_value,
       ROUND(100 * SUM(LineTotal) / SUM(SUM(LineTotal)) OVER (), 1) AS revenue_share_pct
FROM sales
GROUP BY day_type;

-- ************************************************************
-- D. WINDOW FUNCTIONS (5)
-- ************************************************************

-- Q11 (RANK / DENSE_RANK with PARTITION BY) ----------------------
-- Business question: Who are the top 10 customers by spend in each city?
-- PARTITION BY City restarts the ranking per city. RANK leaves gaps after ties,
-- DENSE_RANK does not; both are shown so the difference is visible.


WITH sales AS (
    SELECT t.InvoiceNo, t.InvoiceDate,
           c.CustomerID, c.CustomerName, c.City,
           p.ProductID, p.ProductName, p.Category,
           t.Quantity, t.UnitPrice,
           ROUND(t.Quantity * t.UnitPrice, 2) AS LineTotal
    FROM transactions t
    INNER JOIN customers c ON c.CustomerID = t.CustomerID
    INNER JOIN products  p ON p.ProductID  = t.ProductID
),
customer_value AS (
    SELECT CustomerID, CustomerName, City, ROUND(SUM(LineTotal), 2) AS monetary
    FROM sales
    GROUP BY CustomerID, CustomerName, City
),
ranked AS (
    SELECT *,
           RANK()       OVER (PARTITION BY City ORDER BY monetary DESC) AS rnk,
           DENSE_RANK() OVER (PARTITION BY City ORDER BY monetary DESC) AS dense_rnk
    FROM customer_value
)
SELECT City, CustomerID, customername, monetary, rnk, dense_rnk
FROM ranked
WHERE rnk <= 10
ORDER BY City, rnk;

-- Q12 (NTILE) ----------------------------------------------------
-- Business question: What are each customer's Recency, Frequency and Monetary quintile
-- scores (1 = worst, 5 = best)?
-- Recency is ordered DESC so the MOST RECENT buyers land in the top quintile (score 5).
-- CustomerID is a tie-breaker so the output is deterministic and reproducible in Python.

WITH rfm_base AS (
    SELECT CustomerID,
           DATEDIFF('2025-04-01', MAX(DATE(InvoiceDate))) AS recency,
           COUNT(DISTINCT InvoiceNo)                      AS frequency,
           ROUND(SUM(Quantity * UnitPrice), 2)            AS monetary
    FROM transactions
    GROUP BY CustomerID
)
SELECT CustomerID, recency, frequency, monetary,
       NTILE(5) OVER (ORDER BY recency DESC, CustomerID) AS r_score,
       NTILE(5) OVER (ORDER BY frequency,    CustomerID) AS f_score,
       NTILE(5) OVER (ORDER BY monetary,     CustomerID) AS m_score
FROM rfm_base
ORDER BY CustomerID;

-- Q13 (LAG) ------------------------------------------------------
-- Business question: How many days pass between a customer's consecutive purchases?
-- Collapse line items to one row per invoice first, then LAG() fetches the
-- previous invoice date for the same customer (PARTITION BY CustomerID).

WITH invoices AS (
    SELECT CustomerID, InvoiceNo, DATE(MIN(InvoiceDate)) AS invoice_date
    FROM transactions
    GROUP BY CustomerID, InvoiceNo
),
gaps AS (
    SELECT CustomerID, InvoiceNo, invoice_date,
           DATEDIFF(invoice_date,
                    LAG(invoice_date) OVER (PARTITION BY CustomerID ORDER BY invoice_date, InvoiceNo)) AS days_since_prev
    FROM invoices
)
SELECT COUNT(days_since_prev)              AS repeat_purchases,
       ROUND(AVG(days_since_prev), 1)      AS avg_gap_days,
       MIN(days_since_prev)                AS min_gap_days,
       MAX(days_since_prev)                AS max_gap_days
FROM gaps;

-- For the per-customer detail, replace the final SELECT with:
--   SELECT * FROM gaps WHERE days_since_prev IS NOT NULL ORDER BY CustomerID, invoice_date;


-- Q14 (SUM() OVER, running total) --------------------------------
-- Business question: How does revenue build up cumulatively through the year?

WITH monthly AS (
    SELECT DATE_FORMAT(InvoiceDate, '%Y-%m') AS month,
           ROUND(SUM(Quantity * UnitPrice), 2) AS revenue
    FROM transactions
    GROUP BY DATE_FORMAT(InvoiceDate, '%Y-%m')
)
SELECT month, revenue,
       ROUND(SUM(revenue) OVER (ORDER BY month), 2) AS cumulative_revenue
FROM monthly
ORDER BY month;

-- Q15 (ROW_NUMBER, de-duplication check) -------------------------
-- Business question: Are any repeated line items still left in the sales data?
-- ROW_NUMBER() numbers the rows inside each group of identical lines (same invoice,
-- timestamp, customer, product, quantity, price, store); rn > 1 marks a repeat.
-- Section 2b used exactly this logic in a DELETE and removed 121 hidden duplicates
-- (copies recorded in the two different date formats). Re-running the SELECT now
-- must return 0 rows - proof the clean-up is complete.

SELECT *
FROM (
    SELECT t.*,
           ROW_NUMBER() OVER (
               PARTITION BY InvoiceNo, InvoiceDate, CustomerID, ProductID, Quantity, UnitPrice, StoreID
               ORDER BY LineItemID) AS rn
    FROM transactions t
) x
WHERE rn > 1;

-- ************************************************************
-- E. MULTI-STEP CTEs (2)
-- ************************************************************

-- Q16 (CTE: full RFM pipeline) -----------------------------------
-- Business question: How many customers fall in each RFM segment, and how much
-- revenue does each segment hold?
-- Layers: clean_tx (valid lines only) -> rfm_base (R, F, M per customer)
--         -> rfm_scores (NTILE quintiles) -> rfm_segments (CASE labels) -> summary.
-- Snapshot date is fixed at 2025-04-01 so Recency never drifts.

WITH clean_tx AS (
    SELECT CustomerID, InvoiceNo, InvoiceDate, Quantity * UnitPrice AS amount
    FROM transactions
    WHERE Quantity > 0 AND UnitPrice > 0
),
rfm_base AS (
    SELECT CustomerID,
           DATEDIFF('2025-04-01', MAX(DATE(InvoiceDate))) AS recency,
           COUNT(DISTINCT InvoiceNo)                      AS frequency,
           SUM(amount)                                    AS monetary
    FROM clean_tx
    GROUP BY CustomerID
),
rfm_scores AS (
    SELECT *,
           NTILE(5) OVER (ORDER BY recency DESC, CustomerID) AS r_score,
           NTILE(5) OVER (ORDER BY frequency,    CustomerID) AS f_score,
           NTILE(5) OVER (ORDER BY monetary,     CustomerID) AS m_score
    FROM rfm_base
),
rfm_segments AS (
    SELECT *,
           CASE
               WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
               WHEN r_score >= 3 AND f_score >= 3                  THEN 'Loyal Customers'
               WHEN r_score >= 4 AND f_score <= 2                  THEN 'New Customers'
               WHEN r_score  = 3 AND f_score <= 2                  THEN 'Promising'
               WHEN r_score <= 2 AND f_score >= 4                  THEN 'At-Risk'
               WHEN r_score <= 2 AND f_score  = 3                  THEN 'Need Attention'
               WHEN r_score <= 2 AND f_score <= 2 AND m_score >= 3 THEN 'Hibernating'
               ELSE                                                     'Lost'
           END AS segment
    FROM rfm_scores
)
SELECT segment,
       COUNT(*)                                                    AS customers,
       ROUND(SUM(monetary), 2)                                     AS revenue,
       ROUND(100 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 1)  AS revenue_share_pct,
       ROUND(AVG(recency), 1)                                      AS avg_recency_days,
       ROUND(AVG(frequency), 1)                                    AS avg_frequency
FROM rfm_segments
GROUP BY segment
ORDER BY revenue DESC;

-- To export the customer-level result for the Phase 3 comparison, replace the final
-- SELECT with:  SELECT CustomerID, recency, frequency, monetary, r_score, f_score, m_score, segment
--               FROM rfm_segments ORDER BY CustomerID;   (save as customer_rfm_sql.csv)

-- Q17 (CTE: month-over-month growth) -----------------------------
-- Business question: By what percentage did revenue grow or shrink versus the previous month?
-- LAG() fetches last month's revenue; growth % = (this - last) / last * 100.
-- April 2024 is the first month, so it has no previous month (NULL).


WITH monthly AS (
    SELECT DATE_FORMAT(InvoiceDate, '%Y-%m') AS month,
           SUM(Quantity * UnitPrice)         AS revenue
    FROM transactions
    GROUP BY DATE_FORMAT(InvoiceDate, '%Y-%m')
),
with_prev AS (
    SELECT month, revenue,
           LAG(revenue) OVER (ORDER BY month) AS prev_revenue
    FROM monthly
)
SELECT month,
       ROUND(revenue, 2)      AS revenue,
       ROUND(prev_revenue, 2) AS prev_month_revenue,
       ROUND(100 * (revenue - prev_revenue) / prev_revenue, 1) AS mon_growth_pct
FROM with_prev
ORDER BY month;








