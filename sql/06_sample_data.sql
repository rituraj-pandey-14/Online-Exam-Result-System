-- ============================================================
-- SAMPLE DATA
-- ============================================================
INSERT INTO subjects(subject_code, subject_name, max_marks, pass_marks) VALUES ('CS101', 'Programming in C',        100, 40);
INSERT INTO subjects(subject_code, subject_name, max_marks, pass_marks) VALUES ('CS102', 'Database Management',     100, 40);
INSERT INTO subjects(subject_code, subject_name, max_marks, pass_marks) VALUES ('CS103', 'Web Technologies',        100, 40);
INSERT INTO subjects(subject_code, subject_name, max_marks, pass_marks) VALUES ('CS104', 'Mathematics',             100, 40);
INSERT INTO subjects(subject_code, subject_name, max_marks, pass_marks) VALUES ('CS105', 'Communication Skills',     100, 40);

BEGIN
  exam_pkg.add_student('BCA2026001', 'Ananya Singh',    'ananya@example.com',  DATE '2005-03-14');
  exam_pkg.add_student('BCA2026002', 'Rohan Kumar',     'rohan@example.com',   DATE '2005-07-21');
  exam_pkg.add_student('BCA2026003', 'Priya Sharma',    'priya@example.com',   DATE '2005-11-02');
  exam_pkg.add_student('BCA2026004', 'Aman Verma',      'aman@example.com',    DATE '2004-12-19');
  exam_pkg.add_student('BCA2026005', 'Sneha Jha',       'sneha@example.com',   DATE '2005-05-30');
  exam_pkg.add_student('BCA2026006', 'Rahul Raj',       'rahul@example.com',   DATE '2005-01-08');
  exam_pkg.add_student('BCA2026007', 'Pooja Kumari',    'pooja@example.com',   DATE '2005-09-17');
  exam_pkg.add_student('BCA2026008', 'Vikash Yadav',    'vikash@example.com',  DATE '2004-10-25');
  exam_pkg.add_student('BCA2026009', 'Neha Gupta',      'neha@example.com',    DATE '2005-02-11');
  exam_pkg.add_student('BCA2026010', 'Sandeep Mandal',  'sandeep@example.com', DATE '2005-06-06');

  exam_pkg.create_admin('admin', 'Admin@123');
  COMMIT;
END;
/

DECLARE
  v_exam NUMBER;

  PROCEDURE m(p_roll VARCHAR2, c1 NUMBER, c2 NUMBER, c3 NUMBER, c4 NUMBER, c5 NUMBER) IS
  BEGIN
    exam_pkg.enter_marks(v_exam, p_roll, 'CS101', c1);
    exam_pkg.enter_marks(v_exam, p_roll, 'CS102', c2);
    exam_pkg.enter_marks(v_exam, p_roll, 'CS103', c3);
    exam_pkg.enter_marks(v_exam, p_roll, 'CS104', c4);
    exam_pkg.enter_marks(v_exam, p_roll, 'CS105', c5);
  END m;
BEGIN
  v_exam := exam_pkg.add_exam('BCA Semester 1 - End Term 2026', 1, DATE '2026-11-20');

  m('BCA2026001', 88, 92, 85, 79, 90);
  m('BCA2026002', 72, 68, 75, 64, 70);
  m('BCA2026003', 95, 91, 89, 93, 96);
  m('BCA2026004', 55, 61, 58, 52, 66);
  m('BCA2026005', 81, 84, 79, 77, 85);
  m('BCA2026006', 45, 49, 52, 41, 58);
  m('BCA2026007', 67, 70, 74, 32, 69);   -- fails Mathematics
  m('BCA2026008', 60, 58, 63, 55, 62);
  m('BCA2026009', 78, 82, 80, 74, 88);
  m('BCA2026010', 38, 42, 35, 40, 44);   -- fails C and Web Technologies
  COMMIT;
END;
/
