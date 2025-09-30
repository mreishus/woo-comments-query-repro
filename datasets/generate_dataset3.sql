-- generate_dataset3.sql
USE repro;

-- Be resilient to sql_mode differences
SET SESSION sql_mode = '';

SET @SEED := IFNULL(@SEED, 424242);
SELECT RAND(@SEED);

-- Fresh schema ---------------------------------------------------------------
DROP TABLE IF EXISTS wp_comments;
DROP TABLE IF EXISTS wp_posts;

CREATE TABLE `wp_posts` (
  `ID` bigint(20) unsigned NOT NULL AUTO_INCREMENT,
  `post_author` bigint(20) unsigned NOT NULL DEFAULT 0,
  `post_date` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `post_date_gmt` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `post_content` longtext,
  `post_title` text,
  `post_excerpt` text,
  `post_status` varchar(20) NOT NULL DEFAULT 'publish',
  `comment_status` varchar(20) NOT NULL DEFAULT 'open',
  `ping_status` varchar(20) NOT NULL DEFAULT 'open',
  `post_password` varchar(255) NOT NULL DEFAULT '',
  `post_name` varchar(200) NOT NULL DEFAULT '',
  `to_ping` text,
  `pinged` text,
  `post_modified` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `post_modified_gmt` datetime NOT NULL DEFAULT '0000-00-00 00:00:00',
  `post_content_filtered` longtext,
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

-- Helpers -------------------------------------------------------------------
DROP TABLE IF EXISTS d10;
CREATE TABLE d10 (n TINYINT NOT NULL, PRIMARY KEY (n)) ENGINE=InnoDB;
INSERT INTO d10 (n) VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);

DROP TABLE IF EXISTS nums_100k;
CREATE TABLE nums_100k (n INT NOT NULL PRIMARY KEY) ENGINE=InnoDB;
INSERT INTO nums_100k (n)
SELECT a.n + 10*b.n + 100*c.n + 1000*d.n + 10000*e.n + 1 AS n
FROM d10 a CROSS JOIN d10 b CROSS JOIN d10 c CROSS JOIN d10 d CROSS JOIN d10 e
ORDER BY 1
LIMIT 100000;

-- Date window and sizes ------------------------------------------------------
SET @start_date := '2024-01-01';
SET @end_date   := '2025-09-29';
SET @days := DATEDIFF(@end_date, @start_date) + 1;

SET @product_cnt := 420;     -- ~400–500 products is common for many SMB stores
SET @blog_posts  := 25;      -- small blog
SET @order_cnt   := 12000;   -- ~12k orders over ~21 months (~19/day on average)
SET @reviews_pct := 0.05;    -- 5% of orders yield a review
SET @blog_cmt_cnt := 300;    -- a few hundred blog comments total

-- Products -------------------------------------------------------------------
INSERT INTO wp_posts (post_type, post_title, post_status, post_date, post_date_gmt, post_name, guid)
SELECT
  'product',
  CONCAT('Product ', n),
  'publish',
  DATE_ADD(@start_date, INTERVAL FLOOR(RAND(@SEED*13 + n) * @days) DAY),
  DATE_ADD(@start_date, INTERVAL FLOOR(RAND(@SEED*13 + n) * @days) DAY),
  CONCAT('product-', n),
  CONCAT('https://example.test/?product=', n)
FROM nums_100k
WHERE n <= @product_cnt;

-- Blog posts -----------------------------------------------------------------
INSERT INTO wp_posts (post_type, post_title, post_status, post_date, post_date_gmt, post_name, guid)
SELECT
  'post',
  CONCAT('Blog Post ', n),
  'publish',
  DATE_ADD(@start_date, INTERVAL FLOOR(RAND(@SEED*7 + n) * @days) DAY),
  DATE_ADD(@start_date, INTERVAL FLOOR(RAND(@SEED*7 + n) * @days) DAY),
  CONCAT('blog-post-', n),
  CONCAT('https://example.test/?p=', n)
FROM nums_100k
WHERE n <= @blog_posts;

-- Orders (real Woo post_type: shop_order) ------------------------------------
-- Mild recency bias: 1 - RAND()^1.5 skews dates closer to @end_date.
INSERT INTO wp_posts (post_type, post_title, post_status, post_date, post_date_gmt, post_name, guid)
SELECT
  'shop_order',
  CONCAT('Order #', 100000 + n),
  CASE
    WHEN RAND(@SEED*29 + n) < 0.05 THEN 'wc-cancelled'
    WHEN RAND(@SEED*29 + n) < 0.10 THEN 'wc-refunded'
    WHEN RAND(@SEED*29 + n) < 0.70 THEN 'wc-completed'
    ELSE 'wc-processing'
  END,
  DATE_ADD(@start_date, INTERVAL FLOOR(@days * (1 - POW(RAND(@SEED*17 + n), 1.5))) DAY)
    + INTERVAL FLOOR(RAND(@SEED*23 + n) * 86400) SECOND,
  DATE_ADD(@start_date, INTERVAL FLOOR(@days * (1 - POW(RAND(@SEED*17 + n), 1.5))) DAY)
    + INTERVAL FLOOR(RAND(@SEED*23 + n) * 86400) SECOND,
  CONCAT('order-', 100000 + n),
  CONCAT('https://example.test/?order=', 100000 + n)
FROM nums_100k
WHERE n <= @order_cnt;

-- Order-note counts per order (avg ~3.2 notes, 1..5 with weights) -----------
DROP TEMPORARY TABLE IF EXISTS _order_note_cnt;
CREATE TEMPORARY TABLE _order_note_cnt AS
SELECT
  p.ID AS order_id,
  CASE
    WHEN RAND(p.ID + @SEED*7) < 0.05 THEN 1
    WHEN RAND(p.ID + @SEED*7) < 0.20 THEN 2
    WHEN RAND(p.ID + @SEED*7) < 0.65 THEN 3
    WHEN RAND(p.ID + @SEED*7) < 0.90 THEN 4
    ELSE 5
  END AS notes_cnt
FROM wp_posts p
WHERE p.post_type = 'shop_order';

-- Order notes ---------------------------------------------------------------
-- Generate up to 5 notes per order; timestamps occur after the order's post_date.
-- Note text mixes common messages for realism.
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  o.order_id,
  'WooCommerce',
  'woocommerce@site.test',
  p.post_date
    + INTERVAL (1 + s.n*2 + FLOOR(RAND(@SEED*41 + o.order_id*11 + s.n)*6)) HOUR,
  p.post_date
    + INTERVAL (1 + s.n*2 + FLOOR(RAND(@SEED*41 + o.order_id*11 + s.n)*6)) HOUR,
  ELT(1 + FLOOR(RAND(@SEED*43 + o.order_id*13 + s.n)*8),
      'Order created',
      'Payment complete',
      'Order status changed from pending to processing',
      'Order status changed from processing to completed',
      'Customer note emailed to customer',
      'Tracking info added',
      'Order refunded (partial)',
      'Order updated by system'),
  '1',
  'order_note',
  0
FROM _order_note_cnt o
JOIN wp_posts p ON p.ID = o.order_id
JOIN d10 s ON s.n BETWEEN 1 AND 5
WHERE s.n <= o.notes_cnt;

-- Product popularity tiers for review distribution --------------------------
-- Top 10% heavy (wt=9), next 30% medium (wt=3), rest light (wt=1)
DROP TEMPORARY TABLE IF EXISTS _prod_weights;
CREATE TEMPORARY TABLE _prod_weights AS
SELECT
  p.ID AS product_id,
  CASE
    WHEN RAND(p.ID + @SEED*3) < 0.10 THEN 9
    WHEN RAND(p.ID + @SEED*3) < 0.40 THEN 3
    ELSE 1
  END AS wt
FROM wp_posts p
WHERE p.post_type = 'product';

-- Expand products by weight to get a simple weighted pick list
DROP TEMPORARY TABLE IF EXISTS _prod_weighted;
CREATE TEMPORARY TABLE _prod_weighted AS
SELECT pw.product_id
FROM _prod_weights pw
JOIN d10 m ON m.n BETWEEN 1 AND pw.wt;

-- Reviews (~5% of orders) ---------------------------------------------------
SET @n_reviews := ROUND(@order_cnt * @reviews_pct);

-- Weighted selection of product IDs for @n_reviews reviews
DROP TEMPORARY TABLE IF EXISTS _review_targets;
CREATE TEMPORARY TABLE _review_targets AS
SELECT product_id
FROM (
  SELECT product_id,
         ROW_NUMBER() OVER (ORDER BY RAND(@SEED)) as rn
  FROM _prod_weighted
) t
WHERE rn <= @n_reviews;

-- Insert reviews: ~88% approved, 35% from a "registered user"
INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  t.product_id,
  CONCAT('Customer ', ROW_NUMBER() OVER (ORDER BY t.product_id)),
  CONCAT('customer', ROW_NUMBER() OVER (ORDER BY t.product_id), '@example.test'),
  DATE_ADD(
    @start_date,
    INTERVAL FLOOR(@days * (1 - POW(RAND(@SEED*97 + t.product_id*13), 2))) DAY
  )
  + INTERVAL FLOOR(RAND(@SEED*101 + t.product_id*17) * 86400) SECOND,
  DATE_ADD(
    @start_date,
    INTERVAL FLOOR(@days * (1 - POW(RAND(@SEED*97 + t.product_id*13), 2))) DAY
  )
  + INTERVAL FLOOR(RAND(@SEED*101 + t.product_id*17) * 86400) SECOND,
  CONCAT('Review for product ', t.product_id, ' - Great product! ', ELT(1+FLOOR(RAND(@SEED*109 + t.product_id)*4),
        'Fast shipping.', 'Good value.', 'As described.', 'Would buy again.')),
  IF(RAND(@SEED*113 + t.product_id) < 0.88, '1', '0'),
  'review',
  IF(RAND(@SEED*127 + t.product_id) < 0.35, 1 + FLOOR(RAND(@SEED*131 + t.product_id)*1000), 0)
FROM _review_targets t;

-- Blog comments (~300) ------------------------------------------------------
-- Round-robin across existing blog posts
DROP TEMPORARY TABLE IF EXISTS _blog_posts;
CREATE TEMPORARY TABLE _blog_posts AS
SELECT ID, ROW_NUMBER() OVER (ORDER BY ID) AS rn
FROM wp_posts
WHERE post_type = 'post';

SET @bp_cnt := (SELECT COUNT(*) FROM _blog_posts);

INSERT INTO wp_comments (comment_post_ID, comment_author, comment_author_email,
                         comment_date, comment_date_gmt, comment_content,
                         comment_approved, comment_type, user_id)
SELECT
  bp.ID,
  CONCAT('Visitor ', n),
  CONCAT('visitor', n, '@example.test'),
  DATE_ADD(@start_date, INTERVAL FLOOR(RAND(@SEED*151 + n) * @days) DAY)
    + INTERVAL FLOOR(RAND(@SEED*157 + n) * 86400) SECOND,
  DATE_ADD(@start_date, INTERVAL FLOOR(RAND(@SEED*151 + n) * @days) DAY)
    + INTERVAL FLOOR(RAND(@SEED*157 + n) * 86400) SECOND,
  CONCAT('Nice post! (', n, ')'),
  '1',
  'comment',
  0
FROM (SELECT n FROM nums_100k WHERE n <= @blog_cmt_cnt) gen
JOIN _blog_posts bp
  ON ((gen.n - 1) % @bp_cnt) = (bp.rn - 1);

-- Quick sanity checks --------------------------------------------------------
-- 1) Totals by type
SELECT comment_type, COUNT(*) AS cnt,
       ROUND(100*COUNT(*)/(SELECT COUNT(*) FROM wp_comments), 2) AS pct
FROM wp_comments
GROUP BY comment_type
ORDER BY cnt DESC;

-- 2) Notes per order (distribution)
SELECT notes_cnt, COUNT(*) AS orders
FROM _order_note_cnt
GROUP BY notes_cnt
ORDER BY notes_cnt;

-- 3) Review approval rate
SELECT
  CONCAT(ROUND(100*SUM(comment_approved='1')/NULLIF(COUNT(*),0),2), '%') AS review_approval_rate,
  COUNT(*) AS review_count
FROM wp_comments WHERE comment_type='review';

-- 4) Orders by status
SELECT post_status, COUNT(*) AS orders
FROM wp_posts
WHERE post_type='shop_order'
GROUP BY post_status;

