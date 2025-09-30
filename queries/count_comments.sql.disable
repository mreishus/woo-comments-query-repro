-- name: Count Comments (Comments Page)
-- WP_Comment_Query->get_comment_ids() seen on http://localhost:8081/wp-admin/edit-comments.php
SELECT COUNT(*)
FROM wp_comments JOIN wp_posts
ON wp_posts.ID = wp_comments.comment_post_ID
LEFT JOIN wp_posts AS wp_posts_to_exclude_reviews
ON comment_post_ID = wp_posts_to_exclude_reviews.ID
WHERE ( ( comment_approved = '0'
OR comment_approved = '1' ) )
AND comment_type != 'order_note'
AND comment_type != 'webhook_delivery'
AND comment_type != 'action_log'
AND wp_posts_to_exclude_reviews.post_type NOT IN ('product');
