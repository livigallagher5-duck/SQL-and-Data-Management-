use role STUDENT_CRICKET;  /* Use your own role STUDENT_{ANIMAL}, e.g. STUDENT_TIGER */
use warehouse mqe_wh_xs; 
select *
from MQE.ECON443.STORE_SALES_L6;

--Challenge 2b 

WITH SALES_DEC_DATED AS (
/* Task 1: Pull store-sales lines sold in December 2001 with their sale date. */
    SELECT
        s.ss_item_sk,
        s.ss_ticket_number,
        d.d_date AS sold_date
    FROM MQE.ECON443.STORE_SALES_L6 s
    INNER JOIN SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.DATE_DIM d
        ON s.ss_sold_date_sk = d.d_date_sk
    WHERE DATE_TRUNC('month', d.d_date) = '2001-12-01'::DATE
)   
, RET_DEC_DAYS AS (
/* Task 2: Get each December return's date and its days to return.  */
    SELECT
        r.sr_ticket_number,
        r.sr_item_sk,
        d.d_date AS return_date,
        s.sold_date,
        DATEDIFF('day', s.sold_date, d.d_date) AS days_to_return
    FROM MQE.ECON443.STORE_RETURNS_L6 AS r
    INNER JOIN SALES_DEC_DATED AS s
        ON r.sr_ticket_number = s.ss_ticket_number
        AND r.sr_item_sk = s.ss_item_sk
    LEFT JOIN SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.DATE_DIM AS d
        ON r.sr_returned_date_sk = d.d_date_sk
)
SELECT
/* Task 3: Summarize the distribution of days to return by product category*/
    COALESCE(i.i_category, 'Unknown') AS category,
    CASE
        WHEN r.days_to_return IS NULL THEN 'unknown'
        WHEN r.days_to_return = 0 THEN '0'
        WHEN r.days_to_return <= 30 THEN '1-30'
        WHEN r.days_to_return <= 60 THEN '31-60'
        WHEN r.days_to_return <= 90 THEN '61-90'
        WHEN r.days_to_return <= 120 THEN '91-120'
        ELSE '121+'
    END AS bucket,
    COUNT(*) AS return_count
FROM RET_DEC_DAYS AS r
LEFT JOIN SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.ITEM AS i
    ON r.sr_item_sk = i.i_item_sk
GROUP BY category, bucket
ORDER BY category, MIN(r.days_to_return) NULLS LAST;

--Challenge 3
WITH SALES_STORE AS (
 /*  Task 1: Pull December 2001 store-sales lines with their store and revenue */
    SELECT
        s.ss_store_sk,
        s.ss_item_sk,
        s.ss_ticket_number,
        s.ss_ext_sales_price
    FROM MQE.ECON443.STORE_SALES_L6 s
    INNER JOIN SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.DATE_DIM AS d
        ON s.ss_sold_date_sk = d.d_date_sk
    WHERE LAST_DAY(d.d_date) = '2001-12-31'::DATE
)
, STORE_SALES AS (
   /* Task 2: Total sales revenue per store */
    SELECT
        ss_store_sk,
        SUM(ss_ext_sales_price) AS sales_rev
    FROM SALES_STORE
    GROUP BY ss_store_sk
)
, RET_STORE AS (
    /* Task 3: Pull the returns of those sales, tied to the store that made the sale */
    SELECT
        s.ss_store_sk,
        r.sr_item_sk,
        r.sr_ticket_number,
        r.sr_return_amt
    FROM MQE.ECON443.STORE_RETURNS_L6 AS r
    INNER JOIN SALES_STORE AS s
        ON r.sr_ticket_number = s.ss_ticket_number
        AND r.sr_item_sk = s.ss_item_sk
)
, STORE_RETURNS AS (
    /* Task 4: Total return dollars per store */
    SELECT
        ss_store_sk,
        SUM(sr_return_amt) AS ret_amt
    FROM RET_STORE
    GROUP BY ss_store_sk
)
SELECT
    /* Task 5: List the 50 stores with the lowest return dollar rate */
    st.s_store_sk,
    st.s_store_name,
    ss.sales_rev,
    COALESCE(sr.ret_amt, 0) AS ret_amt,
    COALESCE(sr.ret_amt, 0) / NULLIF(ss.sales_rev, 0) AS ret_rate
FROM SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.STORE st
LEFT JOIN STORE_SALES AS ss
    ON st.s_store_sk = ss.ss_store_sk
LEFT JOIN STORE_RETURNS AS sr
    ON st.s_store_sk = sr.ss_store_sk
ORDER BY ret_rate ASC NULLS LAST, st.s_store_sk
LIMIT 50;

--Challenge 3b
WITH SALES_STORE AS (
    /* Task 1: Pull December 2001 store-sales lines with their store and revenue */
    SELECT
        s.ss_store_sk,
        s.ss_item_sk,
        s.ss_ticket_number,
        s.ss_ext_sales_price
    FROM MQE.ECON443.STORE_SALES_L6 AS s
    INNER JOIN SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.DATE_DIM AS d
        ON s.ss_sold_date_sk = d.d_date_sk
    WHERE LAST_DAY(d.d_date) = '2001-12-31'::DATE
)
, STORE_SALES AS (
    /* Task 2: Total sales revenue per store */
    SELECT
        ss_store_sk,
        SUM(ss_ext_sales_price) AS sales_rev
    FROM SALES_STORE
    GROUP BY ss_store_sk
)
, RET_STORE AS (
    /*Task 3: Pull the returns of those sales, tied to the store that made the sale */
    SELECT
        s.ss_store_sk,
        r.sr_item_sk,
        r.sr_ticket_number,
        r.sr_return_amt
    FROM MQE.ECON443.STORE_RETURNS_L6 AS r
    INNER JOIN SALES_STORE AS s
        ON r.sr_ticket_number = s.ss_ticket_number
        AND r.sr_item_sk = s.ss_item_sk
)
, STORE_RETURNS AS (
    /* Task 4: Total return dollars per store */
    SELECT
        ss_store_sk,
        SUM(sr_return_amt) AS ret_amt
    FROM RET_STORE
    GROUP BY ss_store_sk
)
, RETURN_LEADERBOARD AS (
     /* Task 5: Identify the stores with the highest and lowest return rates */
    SELECT
        st.s_store_sk,
        ss.sales_rev,
        COALESCE(sr.ret_amt, 0) AS ret_amt,
        COALESCE(sr.ret_amt, 0) / NULLIF(ss.sales_rev, 0) AS ret_rate,
        NTILE(100) OVER (ORDER BY COALESCE(sr.ret_amt, 0) / NULLIF(ss.sales_rev, 0), st.s_store_sk) AS ret_rate_percentile
    FROM SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.STORE AS st
    LEFT JOIN STORE_SALES AS ss
        ON st.s_store_sk = ss.ss_store_sk
    LEFT JOIN STORE_RETURNS AS sr
        ON st.s_store_sk = sr.ss_store_sk
    WHERE COALESCE(sr.ret_amt, 0) / NULLIF(ss.sales_rev, 0) IS NOT NULL
    QUALIFY ret_rate_percentile IN (1, 100)
)
SELECT
    /* Task 6: Compare categories in the high-return and low-return stores */
    COALESCE(i.i_category, 'Unknown') AS category,
    s.ss_store_sk AS s_store_sk,
    lb.ret_rate,
    lb.ret_rate_percentile,
    COUNT(s.ss_ticket_number) AS sale_evt_count,
    COUNT(r.sr_ticket_number) AS return_evt_count,
    SUM(s.ss_ext_sales_price) AS sales_amount,
    SUM(r.sr_return_amt) AS return_amount,
    COUNT(r.sr_ticket_number) / NULLIF(COUNT(s.ss_ticket_number), 0) AS return_evt_rate,
    SUM(r.sr_return_amt) / NULLIF(SUM(s.ss_ext_sales_price), 0) AS return_rate_dollar
FROM SALES_STORE AS s
INNER JOIN RETURN_LEADERBOARD AS lb
    ON s.ss_store_sk = lb.s_store_sk
LEFT JOIN SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.ITEM AS i
    ON s.ss_item_sk = i.i_item_sk
LEFT JOIN RET_STORE AS r
    ON s.ss_ticket_number = r.sr_ticket_number
    AND s.ss_item_sk = r.sr_item_sk
GROUP BY
    COALESCE(i.i_category, 'Unknown'),
    s.ss_store_sk,
    lb.ret_rate,
    lb.ret_rate_percentile
ORDER BY
    lb.ret_rate,
    s.ss_store_sk,
    return_rate_dollar DESC NULLS LAST;
    
--Challenge 3c
WITH SALES_STORE AS (
    /* Task 1: Pull December 2001 store-sales lines with their store and revenue */
    SELECT
        s.ss_store_sk,
        s.ss_item_sk,
        s.ss_ticket_number,
        s.ss_ext_sales_price
    FROM MQE.ECON443.STORE_SALES_L6 AS s
    INNER JOIN SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.DATE_DIM AS d
        ON s.ss_sold_date_sk = d.d_date_sk
    WHERE LAST_DAY(d.d_date) = '2001-12-31'::DATE
)
, RET_STORE AS (
    /*  Task 2: Pull the returns of those sales, tied to the store that made the sale */
    SELECT
        s.ss_store_sk,
        r.sr_item_sk,
        r.sr_ticket_number,
        r.sr_return_amt
    FROM MQE.ECON443.STORE_RETURNS_L6 AS r
    INNER JOIN SALES_STORE AS s
        ON r.sr_ticket_number = s.ss_ticket_number
        AND r.sr_item_sk = s.ss_item_sk
)
, STORE_CAT AS (
    /*Task 3: Count sale events per store and category */
    SELECT
        s.ss_store_sk AS store_sk,
        i.i_category AS category,
        COUNT(*) AS sale_evt_count
    FROM SALES_STORE AS s
    INNER JOIN SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.ITEM AS i
        ON s.ss_item_sk = i.i_item_sk
    WHERE s.ss_store_sk IS NOT NULL
      AND i.i_category IS NOT NULL
    GROUP BY s.ss_store_sk, i.i_category
)
, STORE_CAT_RET AS (
    /*Task 4: Count return events per store and category*/
    SELECT
        r.ss_store_sk AS store_sk,
        i.i_category AS category,
        COUNT(*) AS return_evt_count
    FROM RET_STORE AS r
    INNER JOIN SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL.ITEM AS i
        ON r.sr_item_sk = i.i_item_sk
    WHERE r.ss_store_sk IS NOT NULL
      AND i.i_category IS NOT NULL
    GROUP BY r.ss_store_sk, i.i_category
)
, STORE_CAT_RATES AS (
    /* Task 5: Compute the return rate per store and category */
    SELECT
        sc.store_sk,
        sc.category,
        sc.sale_evt_count,
        COALESCE(scr.return_evt_count, 0) AS return_evt_count,
        COALESCE(scr.return_evt_count, 0) / sc.sale_evt_count AS store_return_evt_rate
    FROM STORE_CAT AS sc
    LEFT JOIN STORE_CAT_RET AS scr
        ON sc.store_sk = scr.store_sk
        AND sc.category = scr.category
)
, CAT_BENCH AS (
    /* Task 6: Compute each category's 90th percentile and national return rate */
    SELECT
        category,
        APPROX_PERCENTILE(store_return_evt_rate, 0.90) AS cat_p90_return_evt_rate,
        SUM(return_evt_count)::FLOAT / NULLIF(SUM(sale_evt_count), 0) AS cat_national_return_evt_rate
    FROM STORE_CAT_RATES
    GROUP BY category
)
SELECT
    /* Task 7: Flag the stores at or above the 90th percentile benchmark */
    r.store_sk,
    r.category,
    r.sale_evt_count,
    r.return_evt_count,
    r.store_return_evt_rate,
    b.cat_national_return_evt_rate,
    b.cat_p90_return_evt_rate,
    IFF(r.store_return_evt_rate >= b.cat_p90_return_evt_rate, 1, 0) AS alarm_flag_p90
FROM STORE_CAT_RATES AS r
INNER JOIN CAT_BENCH AS b
    ON r.category = b.category
ORDER BY
    alarm_flag_p90 DESC,
    r.store_return_evt_rate DESC,
    r.category,
    r.store_sk;
