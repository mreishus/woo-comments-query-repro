# Testing WordPress+WOO Comments Query Optimizer Behavior


### The Problem
WordPress needs to fetch recent comments while filtering out WooCommerce reviews:

Full query:
```sql
SELECT wp_comments.comment_ID FROM wp_comments LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews ON comment_post_ID = wp_posts_to_exclude_reviews.ID WHERE ( ( comment_approved = '0' OR comment_approved = '1' ) ) AND comment_type != 'order_note' AND comment_type != 'webhook_delivery' AND comment_type != 'action_log' AND wp_posts_to_exclude_reviews.post_type NOT IN ('product') ORDER BY wp_comments.comment_date_gmt DESC LIMIT 0,25;
```

Note the order by:
```sql
... ORDER BY comment_date_gmt DESC LIMIT 25
```

Depending on whether your recent comments are mostly reviews or regular comments, MySQL might choose wildly different query plans. This repo shows how adding a strategic composite index stabilizes performance across both scenarios:

```sql
CREATE INDEX woo_idx_comment_date_type
  ON wp_comments (comment_date_gmt, comment_type, comment_approved, comment_post_ID);
```

## What's included

The repo includes everything you need to reproduce the findings:

- `docker-compose.yml` - Containers for MySQL 8.0.36 and MariaDB 11.4
- `repro.sql` - Creates test data with two distinct patterns and benchmarks both databases
- `run.sh` - Orchestrates the whole test sequence
- `outputs/` - Stores the results for analysis

## Usage

```bash
# From this directory
chmod +x run.sh
./run.sh

# Inspect results
less outputs/mysql80.out
less outputs/mariadb114.out
```

### What to look for

The tests create two scenarios:

### Scenario 1: Recent comments are mostly reviews

- Without the index: MySQL has to scan deep into the date index, examining tons of rows
- With the index: Clean index-only filtering, no filesort needed

### Scenario 2: Recent comments are mostly regular content

- Without the index: Already performs well due to favorable data distribution
- With the index: Maintains that good performance consistently

The composite index provides predictable performance regardless of your data distribution, eliminating the optimizer's guesswork.

## Notes

- Uses synthetic test data (no real user information)
- Tests against both MySQL 8.0.x and MariaDB 11.4.x
- Uses standard WordPress schema for wp_posts and wp_comments
- Focuses on measurable metrics: execution plans, rows examined, and query timing

## Clean up

```bash
# Stop and remove containers
docker compose down -v  # or: docker-compose down -v
```
