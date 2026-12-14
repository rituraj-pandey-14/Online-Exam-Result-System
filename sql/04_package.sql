-- ============================================================
-- PACKAGE EXAM_PKG : all business logic of the result system
-- ============================================================
CREATE OR REPLACE PACKAGE exam_pkg AS

  PROCEDURE add_student(p_roll_no   VARCHAR2,
                        p_full_name VARCHAR2,
                        p_email     VARCHAR2,
                        p_dob       DATE,
                        p_course    VARCHAR2 DEFAULT 'BCA');

  FUNCTION add_exam(p_exam_name VARCHAR2,
                    p_semester  NUMBER,
                    p_exam_date DATE) RETURN NUMBER;

  PROCEDURE enter_marks(p_exam_id      NUMBER,
                        p_roll_no      VARCHAR2,
                        p_subject_code VARCHAR2,
                        p_marks        NUMBER);

  FUNCTION get_grade(p_percentage NUMBER) RETURN VARCHAR2;

  PROCEDURE generate_results(p_exam_id NUMBER);
  PROCEDURE publish_results(p_exam_id NUMBER);

  -- Student side: roll number + date of birth are required
  PROCEDURE show_result(p_roll_no VARCHAR2, p_dob DATE, p_exam_id NUMBER);
  PROCEDURE get_result_cursor(p_roll_no VARCHAR2, p_dob DATE, p_exam_id NUMBER,
                              p_cursor OUT SYS_REFCURSOR);

  -- Admin side
  PROCEDURE show_toppers(p_exam_id NUMBER, p_top_n NUMBER DEFAULT 3);
  PROCEDURE class_summary(p_exam_id NUMBER);
  PROCEDURE create_admin(p_username VARCHAR2, p_password VARCHAR2);
  FUNCTION  admin_login(p_username VARCHAR2, p_password VARCHAR2) RETURN BOOLEAN;

END exam_pkg;
/

CREATE OR REPLACE PACKAGE BODY exam_pkg AS

  ------------------------------------------------------------
  -- private helpers
  ------------------------------------------------------------
  FUNCTION exam_row(p_exam_id NUMBER) RETURN exams%ROWTYPE IS
    v_exam exams%ROWTYPE;
  BEGIN
    SELECT * INTO v_exam FROM exams WHERE exam_id = p_exam_id;
    RETURN v_exam;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20010, 'Exam not found: ' || p_exam_id);
  END exam_row;

  -- Verifies roll no + DOB, that results are published and that a result exists
  PROCEDURE check_access(p_roll_no    VARCHAR2,
                         p_dob        DATE,
                         p_exam_id    NUMBER,
                         p_student_id OUT NUMBER) IS
    v_exam exams%ROWTYPE;
    v_cnt  NUMBER;
  BEGIN
    BEGIN
      SELECT student_id INTO p_student_id
        FROM students
       WHERE roll_no = UPPER(TRIM(p_roll_no))
         AND TRUNC(dob) = TRUNC(p_dob);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20020, 'Invalid roll number or date of birth.');
    END;

    v_exam := exam_row(p_exam_id);
    IF v_exam.is_published <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20021, 'Result for this exam has not been published yet.');
    END IF;

    SELECT COUNT(*) INTO v_cnt
      FROM results
     WHERE exam_id = p_exam_id AND student_id = p_student_id;
    IF v_cnt = 0 THEN
      RAISE_APPLICATION_ERROR(-20022, 'No result found for this student in the selected exam.');
    END IF;
  END check_access;

  ------------------------------------------------------------
  -- data entry
  ------------------------------------------------------------
  PROCEDURE add_student(p_roll_no   VARCHAR2,
                        p_full_name VARCHAR2,
                        p_email     VARCHAR2,
                        p_dob       DATE,
                        p_course    VARCHAR2 DEFAULT 'BCA') IS
  BEGIN
    INSERT INTO students(roll_no, full_name, email, dob, course)
    VALUES (UPPER(TRIM(p_roll_no)), p_full_name, p_email, p_dob, p_course);
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20030, 'Roll number or email already exists.');
  END add_student;

  FUNCTION add_exam(p_exam_name VARCHAR2,
                    p_semester  NUMBER,
                    p_exam_date DATE) RETURN NUMBER IS
    v_id exams.exam_id%TYPE;
  BEGIN
    INSERT INTO exams(exam_name, semester, exam_date)
    VALUES (p_exam_name, p_semester, p_exam_date)
    RETURNING exam_id INTO v_id;
    RETURN v_id;
  END add_exam;

  PROCEDURE enter_marks(p_exam_id      NUMBER,
                        p_roll_no      VARCHAR2,
                        p_subject_code VARCHAR2,
                        p_marks        NUMBER) IS
    v_exam       exams%ROWTYPE;
    v_student_id students.student_id%TYPE;
    v_subject_id subjects.subject_id%TYPE;
  BEGIN
    v_exam := exam_row(p_exam_id);
    IF v_exam.is_published = 'Y' THEN
      RAISE_APPLICATION_ERROR(-20011, 'Results already published; marks are locked.');
    END IF;

    BEGIN
      SELECT student_id INTO v_student_id
        FROM students WHERE roll_no = UPPER(TRIM(p_roll_no));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20031, 'Student not found: ' || p_roll_no);
    END;

    BEGIN
      SELECT subject_id INTO v_subject_id
        FROM subjects WHERE subject_code = UPPER(TRIM(p_subject_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20032, 'Subject not found: ' || p_subject_code);
    END;

    MERGE INTO marks m
    USING (SELECT p_exam_id AS src_exam, v_student_id AS src_student,
                  v_subject_id AS src_subject, p_marks AS src_marks
             FROM dual) src
       ON (m.exam_id = src.src_exam AND m.student_id = src.src_student
           AND m.subject_id = src.src_subject)
     WHEN MATCHED THEN
       UPDATE SET m.marks_obtained = src.src_marks
     WHEN NOT MATCHED THEN
       INSERT (exam_id, student_id, subject_id, marks_obtained)
       VALUES (src.src_exam, src.src_student, src.src_subject, src.src_marks);
  END enter_marks;

  ------------------------------------------------------------
  -- result processing
  ------------------------------------------------------------
  FUNCTION get_grade(p_percentage NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_percentage >= 90 THEN 'A+'
             WHEN p_percentage >= 80 THEN 'A'
             WHEN p_percentage >= 70 THEN 'B+'
             WHEN p_percentage >= 60 THEN 'B'
             WHEN p_percentage >= 50 THEN 'C'
             WHEN p_percentage >= 40 THEN 'D'
             ELSE 'F'
           END;
  END get_grade;

  PROCEDURE generate_results(p_exam_id NUMBER) IS
    v_exam       exams%ROWTYPE;
    v_cnt        NUMBER;
    v_incomplete NUMBER;
    v_generated  NUMBER;
  BEGIN
    v_exam := exam_row(p_exam_id);
    IF v_exam.is_published = 'Y' THEN
      RAISE_APPLICATION_ERROR(-20011, 'Results already published; cannot regenerate.');
    END IF;

    SELECT COUNT(*) INTO v_cnt FROM marks WHERE exam_id = p_exam_id;
    IF v_cnt = 0 THEN
      RAISE_APPLICATION_ERROR(-20012, 'No marks have been entered for this exam.');
    END IF;

    SELECT COUNT(*) INTO v_incomplete
      FROM (SELECT student_id
              FROM marks
             WHERE exam_id = p_exam_id
             GROUP BY student_id
            HAVING COUNT(*) < (SELECT COUNT(*) FROM subjects));
    IF v_incomplete > 0 THEN
      RAISE_APPLICATION_ERROR(-20013,
        v_incomplete || ' student(s) have marks missing for one or more subjects.');
    END IF;

    DELETE FROM results WHERE exam_id = p_exam_id;

    -- total, percentage and PASS/FAIL (a student fails if ANY subject is below pass marks)
    INSERT INTO results(exam_id, student_id, total_marks, max_total, percentage, status)
    SELECT m.exam_id,
           m.student_id,
           SUM(m.marks_obtained),
           SUM(sb.max_marks),
           ROUND(SUM(m.marks_obtained) * 100 / SUM(sb.max_marks), 2),
           CASE WHEN SUM(CASE WHEN m.marks_obtained < sb.pass_marks THEN 1 ELSE 0 END) = 0
                THEN 'PASS' ELSE 'FAIL' END
      FROM marks m
      JOIN subjects sb ON sb.subject_id = m.subject_id
     WHERE m.exam_id = p_exam_id
     GROUP BY m.exam_id, m.student_id;
    v_generated := SQL%ROWCOUNT;

    UPDATE results
       SET grade = CASE WHEN status = 'FAIL' THEN 'F' ELSE get_grade(percentage) END
     WHERE exam_id = p_exam_id;

    -- rank: passed students first (highest total first), failed students after them
    MERGE INTO results r
    USING (SELECT result_id,
                  RANK() OVER (ORDER BY CASE WHEN status = 'PASS' THEN 0 ELSE 1 END,
                                        total_marks DESC) AS rk
             FROM results
            WHERE exam_id = p_exam_id) x
       ON (r.result_id = x.result_id)
     WHEN MATCHED THEN UPDATE SET r.rank_no = x.rk;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Results generated for ' || v_generated || ' student(s).');
  END generate_results;

  PROCEDURE publish_results(p_exam_id NUMBER) IS
    v_exam exams%ROWTYPE;
    v_cnt  NUMBER;
  BEGIN
    v_exam := exam_row(p_exam_id);
    SELECT COUNT(*) INTO v_cnt FROM results WHERE exam_id = p_exam_id;
    IF v_cnt = 0 THEN
      RAISE_APPLICATION_ERROR(-20014, 'Generate results before publishing.');
    END IF;
    UPDATE exams SET is_published = 'Y' WHERE exam_id = p_exam_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Results published for: ' || v_exam.exam_name);
  END publish_results;

  ------------------------------------------------------------
  -- student side
  ------------------------------------------------------------
  PROCEDURE show_result(p_roll_no VARCHAR2, p_dob DATE, p_exam_id NUMBER) IS
    v_student_id students.student_id%TYPE;
    v_student    students%ROWTYPE;
    v_exam       exams%ROWTYPE;
    v_res        results%ROWTYPE;
  BEGIN
    check_access(p_roll_no, p_dob, p_exam_id, v_student_id);

    SELECT * INTO v_student FROM students WHERE student_id = v_student_id;
    SELECT * INTO v_res FROM results
     WHERE exam_id = p_exam_id AND student_id = v_student_id;
    v_exam := exam_row(p_exam_id);

    DBMS_OUTPUT.PUT_LINE(RPAD('=', 70, '='));
    DBMS_OUTPUT.PUT_LINE('                 ONLINE EXAM RESULT SYSTEM - MARKSHEET');
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 70, '='));
    DBMS_OUTPUT.PUT_LINE('Exam    : ' || v_exam.exam_name);
    DBMS_OUTPUT.PUT_LINE('Name    : ' || v_student.full_name);
    DBMS_OUTPUT.PUT_LINE('Roll No : ' || v_student.roll_no || '    Course: ' || v_student.course);
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));
    DBMS_OUTPUT.PUT_LINE(RPAD('Code', 8) || RPAD('Subject', 32) ||
                         LPAD('Max', 6) || LPAD('Marks', 8) || LPAD('Result', 10));
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));

    FOR r IN (SELECT sb.subject_code, sb.subject_name, sb.max_marks,
                     sb.pass_marks, m.marks_obtained
                FROM marks m
                JOIN subjects sb ON sb.subject_id = m.subject_id
               WHERE m.exam_id = p_exam_id AND m.student_id = v_student_id
               ORDER BY sb.subject_code) LOOP
      DBMS_OUTPUT.PUT_LINE(
        RPAD(r.subject_code, 8) || RPAD(r.subject_name, 32) ||
        LPAD(TO_CHAR(r.max_marks), 6) || LPAD(TO_CHAR(r.marks_obtained), 8) ||
        LPAD(CASE WHEN r.marks_obtained >= r.pass_marks THEN 'Pass' ELSE 'Fail' END, 10));
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));
    DBMS_OUTPUT.PUT_LINE('Total      : ' || v_res.total_marks || ' / ' || v_res.max_total);
    DBMS_OUTPUT.PUT_LINE('Percentage : ' || v_res.percentage || '%');
    DBMS_OUTPUT.PUT_LINE('Grade      : ' || v_res.grade);
    DBMS_OUTPUT.PUT_LINE('Result     : ' || v_res.status);
    DBMS_OUTPUT.PUT_LINE('Rank       : ' || v_res.rank_no);
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 70, '='));
  END show_result;

  -- For front-end / API use (Python, Java, Node ...) instead of DBMS_OUTPUT
  PROCEDURE get_result_cursor(p_roll_no VARCHAR2, p_dob DATE, p_exam_id NUMBER,
                              p_cursor OUT SYS_REFCURSOR) IS
    v_student_id students.student_id%TYPE;
  BEGIN
    check_access(p_roll_no, p_dob, p_exam_id, v_student_id);
    OPEN p_cursor FOR
      SELECT sb.subject_code, sb.subject_name, sb.max_marks, m.marks_obtained,
             CASE WHEN m.marks_obtained >= sb.pass_marks THEN 'Pass' ELSE 'Fail' END AS subject_result
        FROM marks m
        JOIN subjects sb ON sb.subject_id = m.subject_id
       WHERE m.exam_id = p_exam_id AND m.student_id = v_student_id
       ORDER BY sb.subject_code;
  END get_result_cursor;

  ------------------------------------------------------------
  -- admin side
  ------------------------------------------------------------
  PROCEDURE show_toppers(p_exam_id NUMBER, p_top_n NUMBER DEFAULT 3) IS
    v_exam exams%ROWTYPE;
  BEGIN
    v_exam := exam_row(p_exam_id);
    DBMS_OUTPUT.PUT_LINE('TOP ' || p_top_n || ' - ' || v_exam.exam_name);
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));
    FOR r IN (SELECT rs.rank_no, st.roll_no, st.full_name,
                     rs.total_marks, rs.percentage, rs.grade
                FROM results rs
                JOIN students st ON st.student_id = rs.student_id
               WHERE rs.exam_id = p_exam_id
                 AND rs.status = 'PASS'
                 AND rs.rank_no <= p_top_n
               ORDER BY rs.rank_no, st.roll_no) LOOP
      DBMS_OUTPUT.PUT_LINE(
        LPAD(TO_CHAR(r.rank_no), 3) || '  ' || RPAD(r.roll_no, 12) ||
        RPAD(r.full_name, 24) || LPAD(TO_CHAR(r.total_marks), 7) ||
        LPAD(TO_CHAR(r.percentage) || '%', 9) || LPAD(r.grade, 4));
    END LOOP;
  END show_toppers;

  PROCEDURE class_summary(p_exam_id NUMBER) IS
    v_exam  exams%ROWTYPE;
    v_total NUMBER;
    v_pass  NUMBER;
    v_avg   NUMBER;
    v_max   NUMBER;
    v_min   NUMBER;
  BEGIN
    v_exam := exam_row(p_exam_id);
    SELECT COUNT(*),
           NVL(SUM(CASE WHEN status = 'PASS' THEN 1 ELSE 0 END), 0),
           ROUND(AVG(percentage), 2), MAX(percentage), MIN(percentage)
      INTO v_total, v_pass, v_avg, v_max, v_min
      FROM results WHERE exam_id = p_exam_id;

    IF v_total = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No results generated yet for: ' || v_exam.exam_name);
      RETURN;
    END IF;

    DBMS_OUTPUT.PUT_LINE('CLASS SUMMARY - ' || v_exam.exam_name);
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 40, '-'));
    DBMS_OUTPUT.PUT_LINE('Students appeared : ' || v_total);
    DBMS_OUTPUT.PUT_LINE('Passed            : ' || v_pass);
    DBMS_OUTPUT.PUT_LINE('Failed            : ' || (v_total - v_pass));
    DBMS_OUTPUT.PUT_LINE('Pass percentage   : ' || ROUND(v_pass * 100 / v_total, 2) || '%');
    DBMS_OUTPUT.PUT_LINE('Average score     : ' || v_avg || '%');
    DBMS_OUTPUT.PUT_LINE('Highest / Lowest  : ' || v_max || '% / ' || v_min || '%');
  END class_summary;

  PROCEDURE create_admin(p_username VARCHAR2, p_password VARCHAR2) IS
  BEGIN
    INSERT INTO admin_users(username, password_hash)
    VALUES (LOWER(TRIM(p_username)), RAWTOHEX(STANDARD_HASH(p_password, 'SHA256')));
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20040, 'Admin username already exists.');
  END create_admin;

  FUNCTION admin_login(p_username VARCHAR2, p_password VARCHAR2) RETURN BOOLEAN IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM admin_users
     WHERE username = LOWER(TRIM(p_username))
       AND password_hash = RAWTOHEX(STANDARD_HASH(p_password, 'SHA256'));
    RETURN v_cnt = 1;
  END admin_login;

END exam_pkg;
/

SHOW ERRORS PACKAGE exam_pkg
SHOW ERRORS PACKAGE BODY exam_pkg
