-- ============================================================
-- STEP 1: Run ONCE as SYSTEM (or SYS), connected to the PDB
--         (XEPDB1 for Oracle XE 21c, FREEPDB1 for Oracle Free 23ai)
-- ============================================================
CREATE USER exam_admin IDENTIFIED BY ExamPass123
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE SEQUENCE TO exam_admin;
