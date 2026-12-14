-- ============================================================
-- TRIGGERS
-- ============================================================

-- 1) Marks can never exceed the subject's maximum marks
CREATE OR REPLACE TRIGGER trg_marks_validate
BEFORE INSERT OR UPDATE OF marks_obtained ON marks
FOR EACH ROW
DECLARE
  v_max subjects.max_marks%TYPE;
BEGIN
  SELECT max_marks INTO v_max FROM subjects WHERE subject_id = :NEW.subject_id;
  IF :NEW.marks_obtained > v_max THEN
    RAISE_APPLICATION_ERROR(-20001,
      'Marks ' || :NEW.marks_obtained || ' exceed the maximum of ' || v_max);
  END IF;
END;
/

-- 2) Every change to marks is written to the audit log
CREATE OR REPLACE TRIGGER trg_marks_audit
AFTER INSERT OR UPDATE OR DELETE ON marks
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    INSERT INTO audit_log(table_name, action, details)
    VALUES ('MARKS', 'INSERT',
            'student_id=' || :NEW.student_id || ', subject_id=' || :NEW.subject_id ||
            ', marks=' || :NEW.marks_obtained);
  ELSIF UPDATING THEN
    INSERT INTO audit_log(table_name, action, details)
    VALUES ('MARKS', 'UPDATE',
            'student_id=' || :NEW.student_id || ', subject_id=' || :NEW.subject_id ||
            ', marks ' || :OLD.marks_obtained || ' -> ' || :NEW.marks_obtained);
  ELSE
    INSERT INTO audit_log(table_name, action, details)
    VALUES ('MARKS', 'DELETE',
            'student_id=' || :OLD.student_id || ', subject_id=' || :OLD.subject_id ||
            ', marks=' || :OLD.marks_obtained);
  END IF;
END;
/
