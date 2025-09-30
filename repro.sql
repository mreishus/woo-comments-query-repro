USE repro;
-- Be resilient to sql_mode differences
SET SESSION sql_mode = '';  -- Clear all strict modes for WordPress compatibility

SET @SEED := IFNULL(@SEED, 424242);
SELECT RAND(@SEED);

-- WordPress-style tables
DROP TABLE IF EXISTS wp_comments;
DROP TABLE IF EXISTS wp_posts;

DROP TABLE IF EXISTS query_times;
CREATE TABLE query_times (
  id INT AUTO_INCREMENT PRIMARY KEY,
  query_name VARCHAR(100),
  start_time DATETIME(6),
  end_time DATETIME(6),
  duration_ms DECIMAL(10,3)
);

SOURCE /datasets/dataset1.sql;
--
-- === 3) Refresh stats so the optimizer sees the new distribution ===
ANALYZE TABLE wp_comments, wp_posts;

-- Final rows should be 0:
/*
SELECT COUNT(*) AS final_rows
FROM wp_comments c
JOIN wp_posts p ON p.ID = c.comment_post_ID
WHERE c.comment_approved IN ('0','1')
  AND c.comment_type NOT IN ('order_note','webhook_delivery','action_log')
  AND p.post_type <> 'product';

-- Share of non-excluded types ~ 1–2%:
SELECT
  COUNT(*) AS total,
  SUM(comment_type NOT IN ('order_note','webhook_delivery','action_log')) AS non_excluded_types
FROM wp_comments;

-- Timestamp duplication near 1.20:
SELECT COUNT(*) total_rows,
       COUNT(DISTINCT comment_date_gmt) distinct_ts,
       ROUND(COUNT(*)/COUNT(DISTINCT comment_date_gmt), 2) avg_rows_per_ts
FROM wp_comments;
*/

-- === BEGIN: DataSet1 Benchmarks (from ./queries via _generated/bench.sql) ===
SET @DATASET := 'DataSet1';

-- Run all queries before the index
SET @PHASE := 'No index';
SOURCE /_generated/bench.sql;

-- Add the proposed index and analyze
SELECT '--- DataSet1: Adding composite index ---' AS _;
SOURCE /index_creation.sql;
ANALYZE TABLE wp_comments;

-- Run all queries after the index
SELECT '--- DataSet1: With index ---' AS _;
SET @PHASE := 'With new index';
SOURCE /_generated/bench.sql;

-- Clean up index before next scenario
SOURCE /index_drop.sql;
-- === END: DataSet1 Benchmarks ===

-- ============================================================================
-- SCENARIO DataSet2: "eligible-heavy recency" (many eligible rows near the head)
-- ============================================================================
TRUNCATE TABLE wp_comments;

-- First, create posts with realistic ID ranges
TRUNCATE TABLE wp_posts;

SOURCE /datasets/dataset2.sql;

-- Verify the distribution
ANALYZE TABLE wp_posts, wp_comments;

SELECT '\n=== Comment type distribution ===' AS _;
SELECT comment_type, comment_approved, COUNT(*) as count
FROM wp_comments
GROUP BY comment_type, comment_approved
ORDER BY count DESC;

SELECT '\n=== Comments by post type ===' AS _;
SELECT
  p.post_type,
  c.comment_type,
  COUNT(*) as count
FROM wp_comments c
JOIN wp_posts p ON p.ID = c.comment_post_ID
GROUP BY p.post_type, c.comment_type
ORDER BY count DESC;

SELECT '\n=== Top commented posts ===' AS _;
SELECT
  comment_post_ID,
  COUNT(*) as comment_count
FROM wp_comments
GROUP BY comment_post_ID
ORDER BY comment_count DESC
LIMIT 10;

SELECT '\n=== Sept 24-25 spike check ===' AS _;
SELECT
  DATE(comment_date) as day,
  comment_type,
  COUNT(*) as count
FROM wp_comments
WHERE DATE(comment_date) IN ('2025-09-24', '2025-09-25')
GROUP BY day, comment_type;

/* ******************** */
-- === BEGIN: DataSet2 Benchmarks (from ./queries via _generated/bench.sql) ===
SET @DATASET := 'DataSet2';

-- Run all queries before the index
SET @PHASE := 'No index';
SOURCE /_generated/bench.sql;

-- Add the proposed index and analyze
SELECT '--- DataSet2: Adding composite index ---' AS _;
SOURCE /index_creation.sql;
ANALYZE TABLE wp_comments;

-- Run all queries after the index
SELECT '--- DataSet2: With index ---' AS _;
SET @PHASE := 'With new index';
SOURCE /_generated/bench.sql;

-- Clean up index
SOURCE /index_drop.sql;
-- === END: DataSet2 Benchmarks ===

-- === BEGIN: DataSet3 Benchmarks (from ./queries via _generated/bench.sql) ===
TRUNCATE TABLE wp_comments;
TRUNCATE TABLE wp_posts;
SOURCE /datasets/dataset3.sql;

-- Verify the distribution
ANALYZE TABLE wp_posts, wp_comments;
SET @DATASET := 'DataSet3';

-- Run all queries before the index
SET @PHASE := 'No index';
SOURCE /_generated/bench.sql;

-- Add the proposed index and analyze
SELECT '--- DataSet3: Adding composite index ---' AS _;
SOURCE /index_creation.sql;
ANALYZE TABLE wp_comments;

-- Run all queries after the index
SELECT '--- DataSet3: With index ---' AS _;
SET @PHASE := 'With new index';
SOURCE /_generated/bench.sql;

-- Clean up index before next scenario
SOURCE /index_drop.sql;
-- === END: DataSet3 Benchmarks ===

/*
*/

SELECT '=== Summary of all timings (ms) ===' AS _;
SELECT query_name, duration_ms FROM query_times ORDER BY id;
