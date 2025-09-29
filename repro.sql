USE repro;
-- Be resilient to sql_mode differences
SET SESSION sql_mode = '';  -- Clear all strict modes for WordPress compatibility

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


-- Explain: DataSet1: Recent Comments Query
SELECT '--- DataSet1: Recent Comments EXPLAIN ---' AS _;
EXPLAIN SELECT wp_comments.comment_ID FROM wp_comments LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews 
ON comment_post_ID = wp_posts_to_exclude_reviews.ID 
WHERE ( ( comment_approved = '0' OR comment_approved = '1' ) ) AND comment_type != 'order_note' 
AND comment_type != 'webhook_delivery' AND comment_type != 'action_log' 
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product') 
ORDER BY wp_comments.comment_date_gmt DESC LIMIT 0,25;

-- Timing: DataSet1: Recent Comments Query
SET @start = NOW(6);
SELECT wp_comments.comment_ID FROM wp_comments LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews 
ON comment_post_ID = wp_posts_to_exclude_reviews.ID 
WHERE ( ( comment_approved = '0' OR comment_approved = '1' ) ) AND comment_type != 'order_note' 
AND comment_type != 'webhook_delivery' AND comment_type != 'action_log' 
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product') 
ORDER BY wp_comments.comment_date_gmt DESC LIMIT 0,25;
SET @end = NOW(6);
INSERT INTO query_times (query_name, start_time, end_time, duration_ms) 
VALUES ( CONCAT( version(), ' DataSet1: Recent Comments'), @start, @end, TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000);

-- Timing: DataSet1: Count Comments
SET @start = NOW(6);
SELECT COUNT(*)
FROM wp_comments
LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews
ON comment_post_ID = wp_posts_to_exclude_reviews.ID
WHERE ( comment_approved = 'trash' )
AND comment_type != 'order_note'
AND comment_type != 'webhook_delivery'
AND comment_type != 'action_log'
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product');
SET @end = NOW(6);
INSERT INTO query_times (query_name, start_time, end_time, duration_ms) 
VALUES ( CONCAT( version(), ' DataSet1: Count Comments'), @start, @end, TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000);

-- Add the proposed index
SELECT '--- DataSet1: Adding composite index ---' AS _;
SOURCE index_creation.sql;
ANALYZE TABLE wp_comments;

-- Explaining: DataSet1: New Index
SELECT '--- DataSet1: With index EXPLAIN ---' AS _;
EXPLAIN SELECT wp_comments.comment_ID FROM wp_comments LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews 
ON comment_post_ID = wp_posts_to_exclude_reviews.ID 
WHERE ( ( comment_approved = '0' OR comment_approved = '1' ) ) AND comment_type != 'order_note' 
AND comment_type != 'webhook_delivery' AND comment_type != 'action_log' 
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product') 
ORDER BY wp_comments.comment_date_gmt DESC LIMIT 0,25;

-- Timing: DataSet1: Recent Comments With New Index
SET @start = NOW(6);
SELECT wp_comments.comment_ID FROM wp_comments LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews 
ON comment_post_ID = wp_posts_to_exclude_reviews.ID 
WHERE ( ( comment_approved = '0' OR comment_approved = '1' ) ) AND comment_type != 'order_note' 
AND comment_type != 'webhook_delivery' AND comment_type != 'action_log' 
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product') 
ORDER BY wp_comments.comment_date_gmt DESC LIMIT 0,25;
SET @end = NOW(6);
INSERT INTO query_times (query_name, start_time, end_time, duration_ms) 
VALUES ( CONCAT( version(), ' DataSet1: New Index: Recent Comments'), @start, @end, TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000);

-- Timing: DataSet1: Count Comments With Index
SET @start = NOW(6);
SELECT COUNT(*)
FROM wp_comments
LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews
ON comment_post_ID = wp_posts_to_exclude_reviews.ID
WHERE ( comment_approved = 'trash' )
AND comment_type != 'order_note'
AND comment_type != 'webhook_delivery'
AND comment_type != 'action_log'
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product');
SET @end = NOW(6);
INSERT INTO query_times (query_name, start_time, end_time, duration_ms) 
VALUES ( CONCAT( version(), ' DataSet1: New Index: Count Comments'), @start, @end, TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000);

-- Clean up index before next scenario
SOURCE index_drop.sql;

-- ============================================================================
-- SCENARIO DataSet2: "eligible-heavy recency" (many eligible rows near the head)
-- ============================================================================
TRUNCATE TABLE wp_comments;

-- First, create posts with realistic ID ranges
TRUNCATE TABLE wp_posts;

-- Create the 23 main "post" type posts that will get most comments
-- Using high IDs like in client data (around 516k range)
INSERT INTO wp_posts (ID, post_type, post_title, post_status, post_date, post_date_gmt)
VALUES 
  (1, 'post', 'Legacy Post 1', 'publish', '2024-01-01', '2024-01-01'),
  (516462, 'post', 'Migrated Post 1', 'publish', '2025-09-20', '2025-09-20'),
  (516463, 'post', 'Migrated Post 2', 'publish', '2025-09-20', '2025-09-20'),
  (516464, 'post', 'Migrated Post 3', 'publish', '2025-09-20', '2025-09-20'),
  (516466, 'post', 'Migrated Post 4', 'publish', '2025-09-20', '2025-09-20'),
  (516467, 'post', 'Migrated Post 5', 'publish', '2025-09-20', '2025-09-20'),
  (516468, 'post', 'Migrated Post 6', 'publish', '2025-09-20', '2025-09-20'),
  (516469, 'post', 'Migrated Post 7', 'publish', '2025-09-20', '2025-09-20'),
  (516470, 'post', 'Migrated Post 8', 'publish', '2025-09-20', '2025-09-20'),
  (516471, 'post', 'Migrated Post 9', 'publish', '2025-09-20', '2025-09-20'),
  (516472, 'post', 'Migrated Post 10', 'publish', '2025-09-21', '2025-09-21'),
  (516473, 'post', 'Migrated Post 11', 'publish', '2025-09-21', '2025-09-21'),
  (516474, 'post', 'Migrated Post 12', 'publish', '2025-09-21', '2025-09-21'),
  (516475, 'post', 'Migrated Post 13', 'publish', '2025-09-21', '2025-09-21'),
  (516476, 'post', 'Migrated Post 14', 'publish', '2025-09-21', '2025-09-21'),
  (516477, 'post', 'Migrated Post 15', 'publish', '2025-09-21', '2025-09-21'),
  (516478, 'post', 'Migrated Post 16', 'publish', '2025-09-22', '2025-09-22'),
  (516479, 'post', 'Migrated Post 17', 'publish', '2025-09-22', '2025-09-22'),
  (516481, 'post', 'Migrated Post 18', 'publish', '2025-09-22', '2025-09-22'),
  (516482, 'post', 'Migrated Post 19', 'publish', '2025-09-22', '2025-09-22'),
  (516800, 'post', 'Recent Post 20', 'publish', '2025-09-23', '2025-09-23'),
  (516810, 'post', 'Recent Post 21', 'publish', '2025-09-23', '2025-09-23'),
  (516823, 'post', 'Recent Post 22', 'publish', '2025-09-24', '2025-09-24');

-- Create shop_order_placehold posts (34k orders in range 482455-516796)
INSERT INTO wp_posts (ID, post_type, post_title, post_status, post_date, post_date_gmt)
SELECT 
  482455 + FLOOR((516796 - 482455) * (n-1) / 34285.0) AS ID,
  'shop_order_placehold',
  CONCAT('Order #', 482455 + n),
  'publish',
  '2025-01-01' + INTERVAL FLOOR(RAND()*268) DAY,  -- Spread over ~9 months
  '2025-01-01' + INTERVAL FLOOR(RAND()*268) DAY
FROM nums_100k WHERE n BETWEEN 1 AND 34286
ON DUPLICATE KEY UPDATE post_type=VALUES(post_type);

-- Create product posts (sparse, mostly for completeness)
INSERT INTO wp_posts (ID, post_type, post_title, post_status, post_date, post_date_gmt)
SELECT 
  72 + FLOOR((n-1) * 3.54) AS ID,  -- Sparse distribution
  'product',
  CONCAT('Product ', n),
  'publish',
  '2024-01-01' + INTERVAL FLOOR(RAND()*600) DAY,
  '2024-01-01' + INTERVAL FLOOR(RAND()*600) DAY
FROM nums_100k WHERE n BETWEEN 1 AND 100
ON DUPLICATE KEY UPDATE post_type=VALUES(post_type);

-- Add a few pages for realism
INSERT INTO wp_posts (ID, post_type, post_title, post_status, post_date, post_date_gmt)
VALUES 
  (2, 'page', 'About', 'publish', '2024-01-01', '2024-01-01'),
  (3, 'page', 'Contact', 'publish', '2024-01-01', '2024-01-01');

-- Now create comments
TRUNCATE TABLE wp_comments;

-- Step 1: Generate the bulk import on Sept 25 (261k comments) and Sept 24 (64k)
-- These are "comment" type, evenly distributed across the 23 posts
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email, 
                         comment_date, comment_date_gmt, comment_content, 
                         comment_approved, comment_type, user_id)
SELECT
  post_id,
  CONCAT('Imported User ', n),
  CONCAT('import', n, '@example.test'),
  comment_date,
  comment_date,
  CONCAT('Imported comment content from old system - entry ', n),
  '1',
  'comment',
  0
FROM (
  -- Sept 25: 261,791 comments
  SELECT * FROM (
  SELECT 
    CASE (n % 23)
      WHEN 0 THEN 1
      WHEN 1 THEN 516462
      WHEN 2 THEN 516463
      WHEN 3 THEN 516464
      WHEN 4 THEN 516466
      WHEN 5 THEN 516467
      WHEN 6 THEN 516468
      WHEN 7 THEN 516469
      WHEN 8 THEN 516470
      WHEN 9 THEN 516471
      WHEN 10 THEN 516472
      WHEN 11 THEN 516473
      WHEN 12 THEN 516474
      WHEN 13 THEN 516475
      WHEN 14 THEN 516476
      WHEN 15 THEN 516477
      WHEN 16 THEN 516478
      WHEN 17 THEN 516479
      WHEN 18 THEN 516481
      WHEN 19 THEN 516482
      WHEN 20 THEN 516800
      WHEN 21 THEN 516810
      ELSE 516823
    END as post_id,
    '2025-09-25' + INTERVAL FLOOR(RAND()*86400) SECOND as comment_date,
    n
  FROM nums_100k
  CROSS JOIN (SELECT 1 UNION SELECT 2 UNION SELECT 3) m  -- Multiplier to get enough rows
  WHERE n BETWEEN 1 AND 87264
  LIMIT 261791
  ) s1
  
  UNION ALL
  
  -- Sept 24: 64,403 comments
  SELECT 
    CASE (n % 23)
      WHEN 0 THEN 1
      WHEN 1 THEN 516462
      WHEN 2 THEN 516463
      WHEN 3 THEN 516464
      WHEN 4 THEN 516466
      WHEN 5 THEN 516467
      WHEN 6 THEN 516468
      WHEN 7 THEN 516469
      WHEN 8 THEN 516470
      WHEN 9 THEN 516471
      WHEN 10 THEN 516472
      WHEN 11 THEN 516473
      WHEN 12 THEN 516474
      WHEN 13 THEN 516475
      WHEN 14 THEN 516476
      WHEN 15 THEN 516477
      WHEN 16 THEN 516478
      WHEN 17 THEN 516479
      WHEN 18 THEN 516481
      WHEN 19 THEN 516482
      WHEN 20 THEN 516800
      WHEN 21 THEN 516810
      ELSE 516823
    END as post_id,
    '2025-09-24' + INTERVAL FLOOR(RAND()*86400) SECOND as comment_date,
    n + 300000
  FROM nums_100k
  WHERE n BETWEEN 1 AND 64403
) bulk_import;

-- Step 2: Regular comments (remaining ~1.8k across various dates)
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  CASE (FLOOR(RAND()*23))
    WHEN 0 THEN 1
    WHEN 1 THEN 516462
    WHEN 2 THEN 516463
    WHEN 3 THEN 516464
    WHEN 4 THEN 516466
    WHEN 5 THEN 516467
    WHEN 6 THEN 516468
    WHEN 7 THEN 516469
    WHEN 8 THEN 516470
    WHEN 9 THEN 516471
    WHEN 10 THEN 516472
    WHEN 11 THEN 516473
    WHEN 12 THEN 516474
    WHEN 13 THEN 516475
    WHEN 14 THEN 516476
    WHEN 15 THEN 516477
    WHEN 16 THEN 516478
    WHEN 17 THEN 516479
    WHEN 18 THEN 516481
    WHEN 19 THEN 516482
    WHEN 20 THEN 516800
    WHEN 21 THEN 516810
    ELSE 516823
  END,
  CONCAT('Regular User ', n),
  CONCAT('user', n, '@example.test'),
  CASE (n % 14)
    WHEN 0 THEN '2025-12-15'
    WHEN 1 THEN '2025-12-04' 
    WHEN 2 THEN '2025-11-23'
    WHEN 3 THEN '2025-11-08'
    WHEN 4 THEN '2025-10-23'
    WHEN 5 THEN '2025-09-28'
    WHEN 6 THEN '2025-09-27'
    WHEN 7 THEN '2025-09-23'
    WHEN 8 THEN '2025-09-15'
    WHEN 9 THEN '2025-12-24'
    ELSE '2025-09-23'
  END + INTERVAL FLOOR(RAND()*86400) SECOND,
  CASE (n % 14)
    WHEN 0 THEN '2025-12-15'
    WHEN 1 THEN '2025-12-04'
    WHEN 2 THEN '2025-11-23'
    WHEN 3 THEN '2025-11-08'
    WHEN 4 THEN '2025-10-23'
    WHEN 5 THEN '2025-09-28'
    WHEN 6 THEN '2025-09-27'
    WHEN 7 THEN '2025-09-23'
    WHEN 8 THEN '2025-09-15'
    WHEN 9 THEN '2025-12-24'
    ELSE '2025-09-23'
  END + INTERVAL FLOOR(RAND()*86400) SECOND,
  CONCAT('Regular comment ', n),
  '1',
  'comment',
  0
FROM nums_100k WHERE n BETWEEN 1 AND 1432;

-- Step 3: Order notes on the same 23 posts (484k)
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  post_id,
  'System',
  'system@site.test',
  comment_date,
  comment_date,
  'Order processing note',
  '1',
  'order_note',
  0
FROM (
  SELECT 
    CASE (n % 23)
      WHEN 0 THEN 1
      WHEN 1 THEN 516462
      WHEN 2 THEN 516463
      WHEN 3 THEN 516464
      WHEN 4 THEN 516466
      WHEN 5 THEN 516467
      WHEN 6 THEN 516468
      WHEN 7 THEN 516469
      WHEN 8 THEN 516470
      WHEN 9 THEN 516471
      WHEN 10 THEN 516472
      WHEN 11 THEN 516473
      WHEN 12 THEN 516474
      WHEN 13 THEN 516475
      WHEN 14 THEN 516476
      WHEN 15 THEN 516477
      WHEN 16 THEN 516478
      WHEN 17 THEN 516479
      WHEN 18 THEN 516481
      WHEN 19 THEN 516482
      WHEN 20 THEN 516800
      WHEN 21 THEN 516810
      ELSE 516823
    END as post_id,
    NOW() - INTERVAL FLOOR(RAND()*365) DAY as comment_date,
    n
  FROM nums_100k 
  CROSS JOIN (SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5) m
  WHERE n BETWEEN 1 AND 96915
  LIMIT 484573
) order_notes_posts;

-- Step 4: Order notes on shop_order_placehold posts (62k)
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  p.ID,
  'WooCommerce',
  'woocommerce@site.test',
  p.post_date + INTERVAL FLOOR(RAND()*24*7) HOUR,
  p.post_date + INTERVAL FLOOR(RAND()*24*7) HOUR,
  CONCAT('Order status: ', ELT(1 + FLOOR(RAND()*4), 'processing', 'completed', 'shipped', 'refunded')),
  '1',
  'order_note',
  0
FROM wp_posts p
WHERE p.post_type = 'shop_order_placehold'
  AND (RAND() < 0.55 OR p.ID % 3 = 0)  -- ~1.8 notes per order on average
LIMIT 61978;

-- Step 5: Webhook delivery logs (26,880)
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  post_id,
  'Webhook System',
  'webhook@site.test',
  comment_date,
  comment_date,
  CONCAT('Webhook delivered to endpoint: https://api.example.com/hook/', n),
  '1',
  'webhook_delivery',
  0
FROM (
  SELECT 
    CASE (n % 23)
      WHEN 0 THEN 1
      WHEN 1 THEN 516462
      WHEN 2 THEN 516463
      WHEN 3 THEN 516464
      WHEN 4 THEN 516466
      WHEN 5 THEN 516467
      WHEN 6 THEN 516468
      WHEN 7 THEN 516469
      WHEN 8 THEN 516470
      WHEN 9 THEN 516471
      WHEN 10 THEN 516472
      WHEN 11 THEN 516473
      WHEN 12 THEN 516474
      WHEN 13 THEN 516475
      WHEN 14 THEN 516476
      WHEN 15 THEN 516477
      WHEN 16 THEN 516478
      WHEN 17 THEN 516479
      WHEN 18 THEN 516481
      WHEN 19 THEN 516482
      WHEN 20 THEN 516800
      WHEN 21 THEN 516810
      ELSE 516823
    END as post_id,
    NOW() - INTERVAL FLOOR(RAND()*180) DAY as comment_date,
    n
  FROM nums_100k WHERE n BETWEEN 1 AND 26880
) webhooks;

-- Step 6: Action logs (3,320)
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  post_id,
  'Action Logger',
  'logger@site.test',
  comment_date,
  comment_date,
  CONCAT('Action performed: ', ELT(1 + FLOOR(RAND()*4), 'user_login', 'data_export', 'cache_clear', 'backup_complete')),
  '1',
  'action_log',
  0
FROM (
  SELECT 
    CASE (n % 23)
      WHEN 0 THEN 1
      WHEN 1 THEN 516462
      WHEN 2 THEN 516463
      WHEN 3 THEN 516464
      WHEN 4 THEN 516466
      WHEN 5 THEN 516467
      WHEN 6 THEN 516468
      WHEN 7 THEN 516469
      WHEN 8 THEN 516470
      WHEN 9 THEN 516471
      WHEN 10 THEN 516472
      WHEN 11 THEN 516473
      WHEN 12 THEN 516474
      WHEN 13 THEN 516475
      WHEN 14 THEN 516476
      WHEN 15 THEN 516477
      WHEN 16 THEN 516478
      WHEN 17 THEN 516479
      WHEN 18 THEN 516481
      WHEN 19 THEN 516482
      WHEN 20 THEN 516800
      WHEN 21 THEN 516810
      ELSE 516823
    END as post_id,
    NOW() - INTERVAL FLOOR(RAND()*365) DAY as comment_date,
    n
  FROM nums_100k WHERE n BETWEEN 1 AND 3320
) action_logs;

-- Step 7: Add the tiny amount on products (34 order_notes, 26 comments)
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  p.ID,
  'Product System',
  'product@site.test',
  NOW() - INTERVAL FLOOR(RAND()*365) DAY,
  NOW() - INTERVAL FLOOR(RAND()*365) DAY,
  IF(n <= 34, 'Product order note', 'Product comment'),
  '1',
  IF(n <= 34, 'order_note', 'comment'),
  0
FROM (
  SELECT ID, ROW_NUMBER() OVER (ORDER BY RAND()) as n
  FROM wp_posts 
  WHERE post_type = 'product'
  LIMIT 60
) p
WHERE n <= 60;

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

-- Explain: DataSet2: Recent Comments Query
SELECT '--- DataSet2: Recent Comments Query EXPLAIN ---' AS _;
EXPLAIN SELECT wp_comments.comment_ID FROM wp_comments LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews 
ON comment_post_ID = wp_posts_to_exclude_reviews.ID 
WHERE ( ( comment_approved = '0' OR comment_approved = '1' ) ) AND comment_type != 'order_note' 
AND comment_type != 'webhook_delivery' AND comment_type != 'action_log' 
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product') 
ORDER BY wp_comments.comment_date_gmt DESC LIMIT 0,25;

-- Timing: DataSet2: Recent Comments Query
SET @start = NOW(6);
SELECT wp_comments.comment_ID FROM wp_comments LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews 
ON comment_post_ID = wp_posts_to_exclude_reviews.ID 
WHERE ( ( comment_approved = '0' OR comment_approved = '1' ) ) AND comment_type != 'order_note' 
AND comment_type != 'webhook_delivery' AND comment_type != 'action_log' 
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product') 
ORDER BY wp_comments.comment_date_gmt DESC LIMIT 0,25;
SET @end = NOW(6);
INSERT INTO query_times (query_name, start_time, end_time, duration_ms) 
VALUES ( CONCAT( version(), ' DataSet2: Recent Comments'), @start, @end, TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000);

-- Timing: DataSet2: Count Comments
SET @start = NOW(6);
SELECT COUNT(*)
FROM wp_comments
LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews
ON comment_post_ID = wp_posts_to_exclude_reviews.ID
WHERE ( comment_approved = 'trash' )
AND comment_type != 'order_note'
AND comment_type != 'webhook_delivery'
AND comment_type != 'action_log'
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product');
SET @end = NOW(6);
INSERT INTO query_times (query_name, start_time, end_time, duration_ms) 
VALUES ( CONCAT( version(), ' DataSet2: Count Comments'), @start, @end, TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000);

-- Add the proposed index
SELECT '--- DataSet2: Adding composite index ---' AS _;
SOURCE index_creation.sql;
ANALYZE TABLE wp_comments;

-- Explaining: DataSet2: New Index
SELECT '--- DataSet2: With index EXPLAIN ---' AS _;
EXPLAIN SELECT wp_comments.comment_ID FROM wp_comments LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews 
ON comment_post_ID = wp_posts_to_exclude_reviews.ID 
WHERE ( ( comment_approved = '0' OR comment_approved = '1' ) ) AND comment_type != 'order_note' 
AND comment_type != 'webhook_delivery' AND comment_type != 'action_log' 
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product') 
ORDER BY wp_comments.comment_date_gmt DESC LIMIT 0,25;

-- Timing: DataSet2: New Index
SET @start = NOW(6);
SELECT wp_comments.comment_ID FROM wp_comments LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews 
ON comment_post_ID = wp_posts_to_exclude_reviews.ID 
WHERE ( ( comment_approved = '0' OR comment_approved = '1' ) ) AND comment_type != 'order_note' 
AND comment_type != 'webhook_delivery' AND comment_type != 'action_log' 
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product') 
ORDER BY wp_comments.comment_date_gmt DESC LIMIT 0,25;
SET @end = NOW(6);
INSERT INTO query_times (query_name, start_time, end_time, duration_ms) 
VALUES ( CONCAT( version(), ' DataSet2: New Index: Recent Comments'), @start, @end, TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000);

SET @start = NOW(6);
SELECT COUNT(*)
FROM wp_comments
LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews
ON comment_post_ID = wp_posts_to_exclude_reviews.ID
WHERE ( comment_approved = 'trash' )
AND comment_type != 'order_note'
AND comment_type != 'webhook_delivery'
AND comment_type != 'action_log'
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product');
SET @end = NOW(6);
INSERT INTO query_times (query_name, start_time, end_time, duration_ms) 
VALUES ( CONCAT( version(), ' DataSet2: New Indext: Count Comments'), @start, @end, TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000);

/*
*/

SELECT '=== Summary of all timings (ms) ===' AS _;
SELECT query_name, duration_ms FROM query_times ORDER BY id;
