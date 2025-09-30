#!/usr/bin/env bash
mysql -h 127.0.0.1 -P 3307 -uroot -proot < generate_dataset1.sql
mysqldump -h 127.0.0.1 -P 3307 -uroot -proot --no-create-info --skip-triggers --compact repro wp_posts wp_comments > _dataset1.sql
cat preamble.sql _dataset1.sql > dataset1.sql
rm _dataset1.sql
gzip -f dataset1.sql

mysql -h 127.0.0.1 -P 3307 -uroot -proot < generate_dataset2.sql
mysqldump -h 127.0.0.1 -P 3307 -uroot -proot --no-create-info --skip-triggers --compact repro wp_posts wp_comments > _dataset2.sql
cat preamble.sql _dataset2.sql > dataset2.sql
rm _dataset2.sql
gzip -f dataset2.sql

mysql -h 127.0.0.1 -P 3307 -uroot -proot < generate_dataset3.sql
mysqldump -h 127.0.0.1 -P 3307 -uroot -proot --no-create-info --skip-triggers --compact repro wp_posts wp_comments > _dataset3.sql
cat preamble.sql _dataset3.sql > dataset3.sql
rm _dataset3.sql
gzip -f dataset3.sql
