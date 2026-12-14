-- Run from the project root folder after connecting as exam_admin:
--   sql exam_admin/ExamPass123@localhost:1521/XEPDB1 @run_all.sql
SET SERVEROUTPUT ON SIZE UNLIMITED
@sql/00_cleanup.sql
@sql/02_tables.sql
@sql/03_triggers.sql
@sql/04_package.sql
@sql/05_views.sql
@sql/06_sample_data.sql
@sql/07_demo.sql
