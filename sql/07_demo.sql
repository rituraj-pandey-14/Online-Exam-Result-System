-- ============================================================
-- DEMO : generate, publish and view results
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

DECLARE
  v_exam NUMBER;

  PROCEDURE safe_show(p_roll VARCHAR2, p_dob DATE) IS
  BEGIN
    exam_pkg.show_result(p_roll, p_dob, v_exam);
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('>> ' || SQLERRM);
  END safe_show;
BEGIN
  SELECT exam_id INTO v_exam FROM exams
   WHERE exam_name = 'BCA Semester 1 - End Term 2026';

  DBMS_OUTPUT.PUT_LINE('--- 1. Admin login ---');
  DBMS_OUTPUT.PUT_LINE(CASE WHEN exam_pkg.admin_login('admin', 'Admin@123')
                            THEN 'Correct password : LOGIN SUCCESS'
                            ELSE 'Correct password : LOGIN FAILED' END);
  DBMS_OUTPUT.PUT_LINE(CASE WHEN exam_pkg.admin_login('admin', 'wrong')
                            THEN 'Wrong password   : LOGIN SUCCESS'
                            ELSE 'Wrong password   : LOGIN FAILED (expected)' END);

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 2. Generate results ---');
  exam_pkg.generate_results(v_exam);

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 3. Class summary ---');
  exam_pkg.class_summary(v_exam);

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 4. Toppers ---');
  exam_pkg.show_toppers(v_exam, 3);

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 5. Student checks result BEFORE publishing ---');
  safe_show('BCA2026001', DATE '2005-03-14');

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 6. Publish results ---');
  exam_pkg.publish_results(v_exam);

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 7. Student with WRONG date of birth ---');
  safe_show('BCA2026001', DATE '2000-01-01');

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 8. Student with correct details (topper) ---');
  safe_show('BCA2026003', DATE '2005-11-02');

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 9. A failed student ---');
  safe_show('BCA2026010', DATE '2005-06-06');
END;
/

PROMPT
PROMPT --- 10. Published results (view) ---
SELECT roll_no, full_name, total_marks, percentage, grade, status, rank_no
  FROM v_student_results
 ORDER BY rank_no, roll_no;

PROMPT
PROMPT --- 11. Subject-wise statistics (view) ---
SELECT subject_code, subject_name, appeared, avg_marks, highest, lowest, passed
  FROM v_subject_stats
 ORDER BY subject_code;

PROMPT
PROMPT --- 12. Audit log (last 5 entries) ---
SELECT log_id, action, details
  FROM audit_log
 ORDER BY log_id DESC
 FETCH FIRST 5 ROWS ONLY;
