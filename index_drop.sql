-- Drop all test indexes
-- Add DROP statements for any indexes defined in index_creation.sql

DROP INDEX woo_idx_comment_date_type ON wp_comments;
-- DROP INDEX woo_idx_comment_type_new ON wp_comments;

-- Make sure the contents of this file match index_creation.sql
