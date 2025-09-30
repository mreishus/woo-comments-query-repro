-- Index definitions for testing
-- Comment out or remove lines to test different configurations

CREATE INDEX woo_idx_comment_date_type ON wp_comments (comment_date_gmt, comment_type, comment_approved, comment_post_ID);
-- CREATE INDEX woo_idx_comment_type_new ON wp_comments (comment_type, comment_approved, comment_post_ID);

-- Make sure to add matching drop statements to index_drop.sql
