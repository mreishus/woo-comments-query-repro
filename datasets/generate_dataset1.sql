USE repro;
-- Be resilient to sql_mode differences
SET SESSION sql_mode = '';  -- Clear all strict modes for WordPress compatibility

SET @SEED := IFNULL(@SEED, 424242);
SELECT RAND(@SEED);

-- WordPress-style tables
DROP TABLE IF EXISTS wp_comments;
DROP TABLE IF EXISTS wp_posts;

CREATE TABLE `wp_posts` (
  `ID` bigint(20) unsigned NOT NULL AUTO_INCREMENT,
  `post_author` bigint(20) unsigned NOT NULL DEFAULT 0,
  `post_date` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `post_date_gmt` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `post_content` longtext,  -- Changed to nullable
  `post_title` text,         -- Changed to nullable
  `post_excerpt` text,       -- Changed to nullable
  `post_status` varchar(20) NOT NULL DEFAULT 'publish',
  `comment_status` varchar(20) NOT NULL DEFAULT 'open',
  `ping_status` varchar(20) NOT NULL DEFAULT 'open',
  `post_password` varchar(255) NOT NULL DEFAULT '',
  `post_name` varchar(200) NOT NULL DEFAULT '',
  `to_ping` text,            -- Changed to nullable
  `pinged` text,             -- Changed to nullable
  `post_modified` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `post_modified_gmt` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `post_content_filtered` longtext,  -- Changed to nullable
  `post_parent` bigint(20) unsigned NOT NULL DEFAULT 0,
  `guid` varchar(255) NOT NULL DEFAULT '',
  `menu_order` int(11) NOT NULL DEFAULT 0,
  `post_type` varchar(20) NOT NULL DEFAULT 'post',
  `post_mime_type` varchar(100) NOT NULL DEFAULT '',
  `comment_count` bigint(20) NOT NULL DEFAULT 0,
  PRIMARY KEY (`ID`),
  KEY `post_name` (`post_name`(191)),
  KEY `type_status_date` (`post_type`,`post_status`,`post_date`,`ID`),
  KEY `post_parent` (`post_parent`),
  KEY `post_author` (`post_author`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `wp_comments` (
  `comment_ID` bigint(20) unsigned NOT NULL AUTO_INCREMENT,
  `comment_post_ID` bigint(20) unsigned NOT NULL DEFAULT 0,
  `comment_author` tinytext NOT NULL,
  `comment_author_email` varchar(100) NOT NULL DEFAULT '',
  `comment_author_url` varchar(200) NOT NULL DEFAULT '',
  `comment_author_IP` varchar(100) NOT NULL DEFAULT '',
  `comment_date` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `comment_date_gmt` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `comment_content` text NOT NULL,
  `comment_karma` int(11) NOT NULL DEFAULT 0,
  `comment_approved` varchar(20) NOT NULL DEFAULT '1',
  `comment_agent` varchar(255) NOT NULL DEFAULT '',
  `comment_type` varchar(20) NOT NULL DEFAULT 'comment',
  `comment_parent` bigint(20) unsigned NOT NULL DEFAULT 0,
  `user_id` bigint(20) unsigned NOT NULL DEFAULT 0,
  PRIMARY KEY (`comment_ID`),
  KEY `comment_post_ID` (`comment_post_ID`),
  KEY `comment_approved_date_gmt` (`comment_approved`,`comment_date_gmt`),
  KEY `comment_date_gmt` (`comment_date_gmt`),
  KEY `comment_parent` (`comment_parent`),
  KEY `comment_author_email` (`comment_author_email`(10))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- === Helper: a tiny numbers table for bulk inserts (0..9) and a 100k row generator ===
DROP TABLE IF EXISTS d10;
CREATE TABLE d10 (n TINYINT NOT NULL, PRIMARY KEY (n)) ENGINE=InnoDB;
INSERT INTO d10 (n) VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);

DROP TABLE IF EXISTS nums_100k;
CREATE TABLE nums_100k (n INT NOT NULL PRIMARY KEY) ENGINE=InnoDB;

-- 100k rows: 1..100000
INSERT INTO nums_100k (n)
SELECT a.n + 10*b.n + 100*c.n + 1000*d.n + 10000*e.n + 1 AS n
FROM d10 a CROSS JOIN d10 b CROSS JOIN d10 c CROSS JOIN d10 d CROSS JOIN d10 e
ORDER BY 1
LIMIT 100000;

-- ============================================================================
-- SCENARIO DataSet1: Match client distribution - 98.8% order_notes, 1.2% reviews
-- ============================================================================

-- Create shop_order_placehold posts (IDs 5000-115000, sparse)
INSERT INTO wp_posts (ID, post_type, post_title, post_status, post_date, post_date_gmt)
SELECT
  5000 + (n * 1.05) AS ID,  -- Sparse IDs like client data
  'shop_order_placehold',
  CONCAT('Order #', 5000 + n),
  'publish',
  NOW() - INTERVAL FLOOR(RAND()*365) DAY,
  NOW() - INTERVAL FLOOR(RAND()*365) DAY
FROM nums_100k WHERE n BETWEEN 1 AND 105000
ON DUPLICATE KEY UPDATE post_type=VALUES(post_type);

-- Create product posts (IDs 100-185000, very sparse)
INSERT INTO wp_posts (ID, post_type, post_title, post_status, post_date, post_date_gmt)
SELECT
  100 + (n * 400) AS ID,  -- Very sparse for products
  'product',
  CONCAT('Product ', n),
  'publish',
  NOW() - INTERVAL FLOOR(RAND()*730) DAY,
  NOW() - INTERVAL FLOOR(RAND()*730) DAY
FROM nums_100k WHERE n BETWEEN 1 AND 460
ON DUPLICATE KEY UPDATE post_type=VALUES(post_type);

-- Add some other post types for realism
INSERT INTO wp_posts (ID, post_type, post_title, post_status, post_date, post_date_gmt)
SELECT
  1 + (n * 50) AS ID,
  CASE
    WHEN n % 10 = 0 THEN 'page'
    WHEN n % 10 = 1 THEN 'post'
    WHEN n % 10 = 2 THEN 'attachment'
    ELSE 'revision'
  END,
  CONCAT('Content ', n),
  'publish',
  NOW() - INTERVAL FLOOR(RAND()*365) DAY,
  NOW() - INTERVAL FLOOR(RAND()*365) DAY
FROM nums_100k WHERE n BETWEEN 1 AND 500
ON DUPLICATE KEY UPDATE post_type=VALUES(post_type);

-- Now create comments matching client distribution
TRUNCATE TABLE wp_comments;

-- Generate 502k order_notes (avg 4.8 per order)
-- Using a more realistic distribution where some orders have many notes, some have few
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  post_id,
  'WooCommerce',
  'woocommerce@site.test',
  comment_date,
  comment_date,
  CONCAT('Order status changed from ',
         ELT(1 + FLOOR(RAND()*5), 'pending', 'processing', 'completed', 'on-hold', 'refunded')),
  '1',
  'order_note',
  0
FROM (
  SELECT
    p.ID as post_id,
    -- More recent orders get more notes
    p.post_date + INTERVAL (seq * FLOOR(RAND()*72)) HOUR as comment_date,
    seq
  FROM wp_posts p
  CROSS JOIN (
    SELECT 1 as seq UNION SELECT 2 UNION SELECT 3 UNION SELECT 4
    UNION SELECT 5 UNION SELECT 6 UNION SELECT 7 UNION SELECT 8
  ) seqs
  WHERE p.post_type = 'shop_order_placehold'
    -- Variable number of notes per order (1-8, weighted towards 3-5)
    AND seq <= CASE
      WHEN RAND() < 0.1 THEN 1
      WHEN RAND() < 0.2 THEN 2
      WHEN RAND() < 0.5 THEN 4
      WHEN RAND() < 0.7 THEN 5
      WHEN RAND() < 0.85 THEN 6
      ELSE 8
    END
  ORDER BY RAND()
  LIMIT 502726
) order_notes;

-- Generate ~6200 reviews on products (avg 13.4 per product, but concentrated)
-- Match the 91% approval rate
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  post_id,
  CONCAT('Customer', n),
  CONCAT('customer', n, '@example.test'),
  comment_date,
  comment_date,
  CONCAT('Review content ', n),
  IF(n % 100 < 91, '1', '0'),  -- 91% approved
  'review',
  IF(RAND() < 0.3, 1 + FLOOR(RAND()*1000), 0)  -- 30% from registered users
FROM (
  SELECT
    p.ID as post_id,
    NOW() - INTERVAL FLOOR(RAND()*365) DAY as comment_date,
    ROW_NUMBER() OVER (ORDER BY RAND()) as n
  FROM wp_posts p
  CROSS JOIN (
    -- Generate multiple reviews per product
    SELECT 1 as x FROM nums_100k LIMIT 20
  ) multiplier
  WHERE p.post_type = 'product'
    -- Concentrated on popular products (ID=99 gets most reviews)
    AND (
      (p.ID = 100 AND RAND() < 0.45) OR  -- 45% chance for main product
      (p.ID < 1000 AND RAND() < 0.15) OR  -- 15% for early products
      (RAND() < 0.02)  -- 2% for all others
    )
  ORDER BY RAND()
  LIMIT 6164
) reviews;

-- === 1) Target ~1.2% of comments as non-excluded types (e.g., 'review') ===
SET @target_pct := 0.012;  -- tune to 0.010–0.015 as needed

-- How many we have and need:
SET @total := (SELECT COUNT(*) FROM wp_comments);
SET @have  := (SELECT COUNT(*)
               FROM wp_comments
               WHERE comment_type NOT IN ('order_note','webhook_delivery','action_log'));
SET @target := ROUND(@total * @target_pct);
SET @to_add := GREATEST(0, @target - @have);

-- Create a stable product list with row numbers for round-robin assignment
DROP TEMPORARY TABLE IF EXISTS _prod_ids;
CREATE TEMPORARY TABLE _prod_ids AS
SELECT ID, ROW_NUMBER() OVER (ORDER BY ID) AS rn
FROM wp_posts
WHERE post_type = 'product';

SET @prod_cnt := (SELECT COUNT(*) FROM _prod_ids);

-- Add @to_add 'review' rows attached to products only
INSERT INTO wp_comments (
  comment_post_ID, comment_author, comment_author_email,
  comment_date, comment_date_gmt, comment_content,
  comment_approved, comment_type, user_id
)
SELECT
  p.ID,
  CONCAT('Customer', gen.n),
  CONCAT('customer', gen.n, '@example.test'),
  FROM_UNIXTIME(UNIX_TIMESTAMP('2024-01-01') + FLOOR(RAND(gen.n)*3600*24*600)),
  FROM_UNIXTIME(UNIX_TIMESTAMP('2024-01-01') + FLOOR(RAND(gen.n)*3600*24*600)),
  CONCAT('Synthetic review ', gen.n),
  '1',
  'review',
  0
FROM (SELECT n FROM nums_100k WHERE n <= @to_add) AS gen
JOIN _prod_ids AS p
  ON ((gen.n - 1) % @prod_cnt) = (p.rn - 1)
WHERE gen.n <= @to_add;

-- Recompute totals (in case to_add was truncated for any reason)
SET @total := (SELECT COUNT(*) FROM wp_comments);

-- === 2) Make comment_date_gmt near-unique (≈1.20 rows/timestamp) ===
-- Choose a base epoch and craft duplicates at a controlled cadence.
SET @t0 := UNIX_TIMESTAMP('2023-01-01 00:00:00');
UPDATE wp_comments
SET comment_date_gmt = FROM_UNIXTIME(
        @t0 + comment_ID
      + CASE
          WHEN MOD(comment_ID, 5) = 0 THEN -1  -- dup about 20%
          WHEN MOD(comment_ID,30) = 0 THEN  1  -- cancel ~3.3% dupes
          ELSE 0
        END
    ),
    comment_date = comment_date_gmt;

