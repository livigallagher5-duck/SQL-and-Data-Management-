use role STUDENT_CRICKET;  /* Use your own role STUDENT_{ANIMAL}, e.g. STUDENT_TIGER */
use warehouse mqe_wh_xs; 
select *
from MQE.ECON443.L4_SBUX_STORES;   /*(1 row per store)*/
from MQE.ECON443.L4_SBUX_ORDERS;   /*(1 row per order, about 2.2 million rows) */

/*Table schema:

L4_SBUX_STORES
- store_id: unique store ID.
- market: 'Austin', 'San Antonio', or 'St. Louis'.
- store_format: 'Drive-thru', 'Cafe', or 'Kiosk'.
- assigned_group: 'test' (new sparkling menu from 2026-07-28) or 'control'.
  Stores were randomized within each market (cluster randomization).

L4_SBUX_ORDERS
- order_id: unique order ID.
- store_id: store where the order was placed (join to L4_SBUX_STORES).
- order_ts: timestamp of the order.
- customer_id: Rewards member ID. NULL if the customer is not a member.
  A member can order at more than one store.
- n_items: total number of items in the order.
- n_classic_refresher: number of classic Refreshers in the order.
- n_sparkling: number of new sparkling drinks in the order.
  Other items in the order = n_items - n_classic_refresher - n_sparkling.
- revenue: total amount paid for the order.
- wait_sec: seconds from order to hand-off.

Periods:
- Pre-period:  order_ts before 2026-07-28  (2026-06-30 to 2026-07-27, 4 weeks)
- Post-period: order_ts on or after 2026-07-28  (2026-07-28 to 2026-09-21, 8 weeks) */


/*0. Data checks (always do this first).
(a) Report the number of orders, the earliest and latest order_ts, the number
    of distinct stores, and the number of distinct Rewards members.*/
SELECT
    COUNT(*) AS n_orders,
    MIN(order_ts) AS earliest_order_ts,
    MAX(order_ts) AS latest_order_ts,
    COUNT(DISTINCT store_id) AS n_stores,
    COUNT(DISTINCT customer_id) AS n_rewards_members
FROM MQE.ECON443.L4_SBUX_ORDERS;

/*(b) Report the number of orders and the total number of sparkling drinks for
    each assigned_group x period (4 rows). Sparkling drinks should only appear
    in one of the four cells. Do they?*/
    
SELECT
    s.assigned_group,
    CASE
        WHEN o.order_ts < '2026-07-28'::DATE THEN 'pre'
        ELSE 'post'
    END AS period,
    COUNT(*) AS n_orders,
    SUM(o.n_sparkling) AS n_sparkling
FROM MQE.ECON443.L4_SBUX_ORDERS o
JOIN MQE.ECON443.L4_SBUX_STORES s
    ON o.store_id = s.store_id
GROUP BY 1,2
ORDER BY 1, 2;

/* 
1. Daily volume per store.
Build a store-day table: one row per (store_id, order date), with the number
of orders, classic Refreshers, sparkling drinks, other items, and revenue for
that store on that day. (Check: 200 stores x 84 days = 16,800 rows.)
Using that table, report for each assigned_group x period the AVERAGE PER
STORE PER DAY of: orders, classic Refreshers, sparkling drinks, other items,
and revenue (a 4-row table).
Then compute the difference-in-differences for each metric:
  (test post - test pre) - (control post - control pre).
In 1-2 sentences: did the new menu bring in more customers, or did it change
what customers bought? */

SELECT /* building table */
    o.store_id,
    TO_DATE(o.order_ts) AS order_date,
    COUNT (*) AS n_orders,
    SUM(o.n_classic_refresher) AS n_classic, sUM(o.n_sparkling) AS n_sparkling,
    SUM(o.n_items - o.n_classic_refresher - o.n_sparkling) AS n_other,
    SUM(o.revenue) AS total_revenue
FROM MQE. ECON443.L4_SBUX_ORDERS o
GROUP BY 1,2
ORDER BY 1,2;

WITH store_day AS ( /* report for each assigned_group x period the AVG PER
STORE PER DAY of: orders, classic Refreshers, sparkling drinks, other items, and revenue. */
    SELECT
        store_id,
        TO_DATE(order_ts) AS order_date,
        COUNT(*) AS n_orders,
        SUM(n_classic_refresher) AS n_classic,
        SUM(n_sparkling) AS n_sparkling,
        SUM(n_items - n_classic_refresher - n_sparkling) AS n_other,
        SUM(revenue) AS total_revenue
    FROM MQE.ECON443.L4_SBUX_ORDERS
    GROUP BY 1, 2
)
SELECT
    s.assigned_group,
    CASE 
        WHEN d.order_date < '2026-07-28'::DATE THEN 'pre' ELSE 'post' END AS period,
    AVG(d.n_orders) AS avg_orders,
    AVG(d.n_classic) AS avg_classic,
    AVG(d.n_sparkling) AS avg_sparkling,
    AVG(d.total_revenue) AS avg_revenue
FROM store_day d
JOIN MQE.ECON443.L4_SBUX_STORES s
    ON d.store_id = s.store_id
GROUP BY 1, 2
ORDER BY 1, 2;

WITH store_day AS ( /* set up for DiD */
    SELECT
        o.store_id,
        TO_DATE(o.order_ts) AS order_date,
        COUNT(*) AS n_orders, 
        SUM(o.n_classic_refresher) AS n_classic, 
        SUM(o.n_sparkling) AS n_sparkling,
        SUM(o.n_items - o.n_classic_refresher - o.n_sparkling) AS n_other,
        SUM(o.revenue) AS total_revenue
FROM MQE.ECON443.L4_SBUX_ORDERS o
GROUP BY 1,2
),

group_period AS(
    SELECT
        s.assigned_group,
        CASE
            WHEN d.order_date < '2026-07-28'::DATE THEN 'pre'
            ELSE 'post'
        END AS period,
        AVG(d.n_orders) AS avg_orders,
        AVG(d.n_classic) AS avg_classic,
        AVG(d.n_sparkling) AS avg_sparkling,
        AVG(d.n_other) AS avg_other,
        AVG(d.total_revenue) AS avg_revenue
FROM store_day d
JOIN MQE.ECON443.L4_SBUX_STORES s
    ON d.store_id = s.store_id
    GROUP BY 1,2
)
SELECT /* compute DiD */
    MAX(CASE WHEN assigned_group = 'test' AND period = 'post' THEN avg_orders END)
  - MAX(CASE WHEN assigned_group = 'test' AND period = 'pre' THEN avg_orders END)
  - MAX(CASE WHEN assigned_group = 'control' AND period = 'post' THEN avg_orders END)
  + MAX(CASE WHEN assigned_group = 'control' AND period = 'pre' THEN avg_orders END) AS did_orders,
  
    MAX(CASE WHEN assigned_group = 'test' AND period = 'post' THEN avg_classic END)
  - MAX(CASE WHEN assigned_group = 'test' AND period = 'pre' THEN avg_classic END)
  - MAX(CASE WHEN assigned_group = 'control' AND period = 'post' THEN avg_classic END)
  + MAX(CASE WHEN assigned_group = 'control' AND period = 'pre' THEN avg_classic END) AS did_classic,
  
    MAX(CASE WHEN assigned_group = 'test' AND period = 'post' THEN avg_sparkling END)
  - MAX(CASE WHEN assigned_group = 'test' AND period = 'pre' THEN avg_sparkling END)
  - MAX(CASE WHEN assigned_group = 'control' AND period = 'post' THEN avg_sparkling END)
  + MAX(CASE WHEN assigned_group = 'control' AND period = 'pre' THEN avg_sparkling END) AS did_sparkling,
  
    MAX(CASE WHEN assigned_group = 'test' AND period = 'post' THEN avg_other END)
  - MAX(CASE WHEN assigned_group = 'test' AND period = 'pre' THEN avg_other END)
  - MAX(CASE WHEN assigned_group = 'control' AND period = 'post' THEN avg_other END)
  + MAX(CASE WHEN assigned_group = 'control' AND period = 'pre'  THEN avg_other END) AS did_other,
  
    MAX(CASE WHEN assigned_group = 'test' AND period = 'post' THEN avg_revenue END)
  - MAX(CASE WHEN assigned_group = 'test' AND period = 'pre' THEN avg_revenue END)
  - MAX(CASE WHEN assigned_group = 'control' AND period = 'post' THEN avg_revenue END)
  + MAX(CASE WHEN assigned_group = 'control' AND period = 'pre' THEN avg_revenue END) AS did_revenue
FROM group_period;

/* The new menu item did not bring in new customers, it just changed what people bought. The DiD results shows an overall decrease in daily orders by 0.24 units, while sparkling water saled increased by 7.33 units. The sales of other items declined. */

/*2. Weekly trend (for a chart).
Define week_num = FLOOR(DATEDIFF(day, '2026-06-30'::date, TO_DATE(order_ts)) / 7) + 1.
Weeks 1-4 are the pre-period; the launch is the first day of week 5.
For each week_num and assigned_group, report the average revenue per store
per day and the average sparkling drinks per store per day. Add a column with
the revenue gap (test - control) for each week (12 rows, one per week, is a
convenient layout). Make a line chart in Excel.
In 1-2 sentences: the revenue gap is not zero before launch. Why not, and
how does difference-in-differences deal with it?*/

WITH store_day AS ( /* make daily totals */
    SELECT
    o.store_id,
    TO_DATE(o.order_ts) AS order_date,
    FLOOR(DATEDIFF(day, '2026-06-30':: date, TO_DATE(o.order_ts)) / 7) + 1 AS week_num,
    SUM(o.n_sparkling) AS daily_sparkling,
    SUM(o.revenue) AS daily_revenue
FROM MQE.ECON443.L4_SBUX_ORDERS o
GROUP BY 1, 2, 3
),

weekly AS ( /* calculate averages by week */
    SELECT
        d.week_num,
        s.assigned_group,
        AVG(d.daily_sparkling) AS avg_daily_sparkling,
        AVG(d.daily_revenue) AS avg_daily_revenue
    FROM store_day d
    JOIN MQE.ECON443.L4_SBUX_STORES s
        ON d.store_id = s.store_id
    GROUP BY 1, 2
)
SELECT
    week_num, 
    assigned_group, 
    avg_daily_revenue, 
    avg_daily_sparkling,
    ROUND(
        MAX(CASE WHEN assigned_group = 'test' THEN avg_daily_revenue END) OVER (PARTITION BY week_num)
        - MAX(CASE WHEN assigned_group = 'control' THEN avg_daily_revenue END) OVER (PARTITION BY week_num)
    , 2) AS revenue_gap
FROM weekly
ORDER BY 1, 2;
/* before the launch, there is a positive gap between the test and crontrol stores. Therefore, the stores had a higher average daily revenue. The Difference-in-Difference calculates the change in revenue before and after the launch for both the test and control stores. */

/*3. Where to launch first?
(a) For each TEST store, compute sparkling drinks per 100 orders in the post-period. Report the top 3 stores in EACH market (store_id, market, store_format, n_orders, sparkling drinks per 100 orders). Break ties by the smaller store_id. */

WITH store_sales AS (
    SELECT
        o.store_id,
        s.market,
        s.store_format,
        COUNT(*) AS n_orders,
        SUM(o.n_sparkling) AS n_sparkling,
        100.0 * SUM(o.n_sparkling) / SUM(n_) AS sparkling_per_100
    FROM MQE.ECON443.L4_SBUX_ORDERS o
    JOIN MQE.ECON443.L4_SBUX_STORES s
        ON o.store_id = s.store_id
    WHERE s.assigned_group = 'test'
        AND TO_DATE(o.order_ts) >= '2026-07-28'::date
        AND TO_DATE(o.order_ts) <= '2026-09-21'::date
    GROUP BY 1, 2, 3
),

ranked_stores AS ( /* now we rank */
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY market
            ORDER BY sparkling_per_100 DESC, store_id ASC
        ) AS store_rank
    FROM store_sales
)
SELECT 
    store_id,
    market,
    store_format,
    n_orders,
    sparkling_per_100
FROM ranked_stores
WHERE store_rank <= 3
ORDER BY market, store_rank; f

/* (b) For each store_format, report the number of test stores and the average
    (across stores) of sparkling drinks per 100 orders. */

WITH store_sales AS ( /* basically same as above but for stores */
    SELECT
        o.store_id,
        s.store_format,
        COUNT(*) AS n_orders,
        100.0 * SUM(o.n_sparkling) / NULLIF(COUNT(*), 0)
            AS sparkling_per_100
    FROM MQE.ECON443.L4_SBUX_ORDERS o
    JOIN MQE.ECON443.L4_SBUX_STORES s
        ON o.store_id = s.store_id
    WHERE s.assigned_group = 'test'
        AND TO_DATE(o.order_ts) >= '2026-07-28'::date
    GROUP BY 1, 2
)

SELECT /* now calculate average sales */
    store_format,
    COUNT(*) AS n_test_stores,
    AVG(sparkling_per_100)
        AS avg_sparkling_per_100
FROM store_sales
GROUP BY 1
ORDER BY 1;

/* In 1-2 sentences: how much would you trust the Kiosk number, and why? */

/* I wouldn't trust the kiosk numbers much because there are very few test stores for kiosk compared to the cafe and drive through. While all three store formats are relatively small in terms of sample size, the kiosk number is significantly smaller. */
