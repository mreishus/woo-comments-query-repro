-- name: Count Comments Group by Approved Status
-- From: https://github.com/woocommerce/woocommerce/issues/54286 - I haven't reproduced this locally
SELECT comment_approved, COUNT(*) AS num_comments
FROM wp_comments
LEFT JOIN wp_posts ON comment_post_ID = wp_posts.ID
WHERE comment_type NOT IN ('action_log', 'order_note', 'webhook_delivery') AND wp_posts.post_type NOT IN ('product')
GROUP BY comment_approved
;
