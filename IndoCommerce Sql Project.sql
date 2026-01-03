-- 1. Calculate monthly recurring revenue (MRR) and growth rates.
WITH monthly_revenue AS (
    SELECT 
        DATE_TRUNC('month', o.order_date)::DATE AS revenue_month,
        SUM(oi.quantity * oi.price) AS total_revenue
    FROM orders o
    JOIN order_items oi 
        ON o.order_id = oi.order_id
    WHERE o.order_status = 'Completed'
    GROUP BY 1
),
revenue_lag AS (
    SELECT 
        revenue_month,
        total_revenue,
        LAG(total_revenue) OVER (ORDER BY revenue_month) AS prev_month_revenue
    FROM monthly_revenue
)
SELECT 
    revenue_month,
    total_revenue,
    ROUND(
        (
            (total_revenue - prev_month_revenue)
            / NULLIF(prev_month_revenue, 0)
            * 100
        )::NUMERIC,
        2
    ) AS growth_rate_pct
FROM revenue_lag
ORDER BY revenue_month;

-- 2. Identify top-performing products and categories.
WITH product_performance AS (
    SELECT 
        p.category,
        p.product_name,
        SUM(oi.quantity * oi.price) AS total_revenue,
        COUNT(DISTINCT o.order_id) AS total_orders
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'Completed'
    GROUP BY 1, 2
)
SELECT 
    category,
    product_name,
    total_revenue,
    DENSE_RANK() OVER (PARTITION BY category ORDER BY total_revenue DESC) AS category_rank
FROM product_performance
ORDER BY category, category_rank;

-- 3. Analyze customer cohorts based on signup month.
WITH customer_cohorts AS (
    SELECT 
        customer_id,
        DATE_TRUNC('month', signup_date)::DATE AS cohort_month
    FROM customers
),
order_activity AS (
    SELECT 
        cc.cohort_month,
        DATE_PART('month', AGE(DATE_TRUNC('month', o.order_date), cc.cohort_month)) AS month_number,
        COUNT(DISTINCT o.customer_id) AS active_customers
    FROM orders o
    JOIN customer_cohorts cc ON o.customer_id = cc.customer_id
    WHERE o.order_status = 'Completed'
    GROUP BY 1, 2
)
SELECT 
    cohort_month,
    month_number,
    active_customers
FROM order_activity
ORDER BY cohort_month, month_number;

-- 4. Measure churn by detecting customers with no purchases in the last 6 months.
WITH last_purchase AS (
    SELECT 
        customer_id,
        MAX(order_date) AS latest_order_date
    FROM orders
    WHERE order_status = 'Completed'
    GROUP BY 1
),
reference_date AS (
    SELECT MAX(order_date) AS current_date FROM orders
)
SELECT 
    c.customer_id,
    c.country,
    lp.latest_order_date
FROM customers c
LEFT JOIN last_purchase lp ON c.customer_id = lp.customer_id
CROSS JOIN reference_date rd
WHERE lp.latest_order_date < rd.current_date - INTERVAL '6 months'
   OR lp.latest_order_date IS NULL;

-- 5. Compare performance across customer segments and regions.

SELECT 
    c.country,
    c.segment,
    COUNT(DISTINCT o.order_id) AS total_orders,
    SUM(oi.quantity * oi.price) AS total_revenue,
    ROUND(
        (
            SUM(oi.quantity * oi.price)
            / NULLIF(COUNT(DISTINCT o.order_id), 0)
        )::NUMERIC,
        2
    ) AS avg_order_value
FROM customers c
JOIN orders o 
    ON c.customer_id = o.customer_id
JOIN order_items oi 
    ON o.order_id = oi.order_id
WHERE o.order_status = 'Completed'
GROUP BY c.country, c.segment
ORDER BY total_revenue DESC;
