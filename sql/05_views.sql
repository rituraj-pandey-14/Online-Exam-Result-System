-- ============================================================
-- VIEWS
-- ============================================================
-- Published results only
CREATE OR REPLACE VIEW v_student_results AS
SELECT e.exam_id, e.exam_name, s.roll_no, s.full_name,
       r.total_marks, r.max_total, r.percentage, r.grade, r.status, r.rank_no
  FROM results r
  JOIN students s ON s.student_id = r.student_id
  JOIN exams    e ON e.exam_id    = r.exam_id
 WHERE e.is_published = 'Y';

-- Subject-wise analysis
CREATE OR REPLACE VIEW v_subject_stats AS
SELECT m.exam_id, sb.subject_code, sb.subject_name,
       COUNT(*)                       AS appeared,
       ROUND(AVG(m.marks_obtained),2) AS avg_marks,
       MAX(m.marks_obtained)          AS highest,
       MIN(m.marks_obtained)          AS lowest,
       SUM(CASE WHEN m.marks_obtained >= sb.pass_marks THEN 1 ELSE 0 END) AS passed
  FROM marks m
  JOIN subjects sb ON sb.subject_id = m.subject_id
 GROUP BY m.exam_id, sb.subject_code, sb.subject_name;
