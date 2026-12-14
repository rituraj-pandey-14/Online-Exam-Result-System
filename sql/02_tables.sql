-- ============================================================
-- TABLES  (identity columns need Oracle 12c or newer)
-- ============================================================
CREATE TABLE students (
  student_id  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  roll_no     VARCHAR2(20)  NOT NULL UNIQUE,
  full_name   VARCHAR2(100) NOT NULL,
  email       VARCHAR2(120) UNIQUE,
  dob         DATE          NOT NULL,
  course      VARCHAR2(50)  DEFAULT 'BCA' NOT NULL,
  created_at  DATE          DEFAULT SYSDATE NOT NULL
);

CREATE TABLE subjects (
  subject_id    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  subject_code  VARCHAR2(10)  NOT NULL UNIQUE,
  subject_name  VARCHAR2(100) NOT NULL,
  max_marks     NUMBER(3)     DEFAULT 100 NOT NULL,
  pass_marks    NUMBER(3)     DEFAULT 40  NOT NULL,
  CONSTRAINT ck_subject_marks CHECK (pass_marks <= max_marks)
);

CREATE TABLE exams (
  exam_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  exam_name     VARCHAR2(100) NOT NULL,
  semester      NUMBER(2)     NOT NULL,
  exam_date     DATE          NOT NULL,
  is_published  CHAR(1) DEFAULT 'N' NOT NULL,
  CONSTRAINT ck_exam_published CHECK (is_published IN ('Y', 'N'))
);

CREATE TABLE marks (
  mark_id         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  exam_id         NUMBER NOT NULL REFERENCES exams(exam_id)       ON DELETE CASCADE,
  student_id      NUMBER NOT NULL REFERENCES students(student_id) ON DELETE CASCADE,
  subject_id      NUMBER NOT NULL REFERENCES subjects(subject_id),
  marks_obtained  NUMBER(5,2) NOT NULL,
  CONSTRAINT ck_marks_positive CHECK (marks_obtained >= 0),
  CONSTRAINT uq_marks UNIQUE (exam_id, student_id, subject_id)
);

CREATE TABLE results (
  result_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  exam_id       NUMBER NOT NULL REFERENCES exams(exam_id)       ON DELETE CASCADE,
  student_id    NUMBER NOT NULL REFERENCES students(student_id) ON DELETE CASCADE,
  total_marks   NUMBER(7,2) NOT NULL,
  max_total     NUMBER(7,2) NOT NULL,
  percentage    NUMBER(5,2) NOT NULL,
  grade         VARCHAR2(2),
  status        VARCHAR2(4) NOT NULL,
  rank_no       NUMBER,
  generated_at  DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT ck_result_status CHECK (status IN ('PASS', 'FAIL')),
  CONSTRAINT uq_results UNIQUE (exam_id, student_id)
);

CREATE TABLE admin_users (
  admin_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  username       VARCHAR2(50) NOT NULL UNIQUE,
  password_hash  VARCHAR2(64) NOT NULL,
  created_at     DATE DEFAULT SYSDATE NOT NULL
);

CREATE TABLE audit_log (
  log_id        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  table_name    VARCHAR2(30) NOT NULL,
  action        VARCHAR2(10) NOT NULL,
  performed_by  VARCHAR2(50) DEFAULT USER NOT NULL,
  performed_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  details       VARCHAR2(400)
);

CREATE INDEX idx_marks_student   ON marks(student_id);
CREATE INDEX idx_results_exam_rk ON results(exam_id, rank_no);
