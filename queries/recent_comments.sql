-- name: Recent Comments
-- WP_Comment_Query->get_comment_ids() from wp_dashboard_recent_comments(), seen on /wp-admin/
SELECT wp_comments.comment_ID
FROM wp_comments
LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews
  ON comment_post_ID = wp_posts_to_exclude_reviews.ID
WHERE ((comment_approved = '0' OR comment_approved = '1'))
  AND comment_type != 'order_note'
  AND comment_type != 'webhook_delivery'
  AND comment_type != 'action_log'
  AND wp_posts_to_exclude_reviews.post_type NOT IN ('product')
ORDER BY wp_comments.comment_date_gmt DESC
LIMIT 0,25;
;
