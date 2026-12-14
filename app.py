"""Online Exam Result System - Flask front end for the Oracle PL/SQL package exam_pkg."""
import datetime
import os
import secrets
from functools import wraps

import oracledb
from flask import (Flask, abort, flash, redirect, render_template, request,
                   session, url_for)

from db import get_conn, ora_message, query

app = Flask(__name__)
app.secret_key = os.environ.get("SECRET_KEY", "change-this-secret-in-production")


# ----------------------------------------------------------------- security
@app.before_request
def csrf_protect():
    if request.method == "POST":
        token = session.get("_csrf")
        if not token or token != request.form.get("_csrf"):
            abort(400, "Invalid or missing CSRF token. Go back and reload the page.")


@app.context_processor
def inject_globals():
    if "_csrf" not in session:
        session["_csrf"] = secrets.token_hex(16)
    return {"csrf_token": session["_csrf"], "is_admin": bool(session.get("admin"))}


def admin_required(view):
    @wraps(view)
    def wrapper(*args, **kwargs):
        if not session.get("admin"):
            flash("Please log in as admin.", "warning")
            return redirect(url_for("admin_login"))
        return view(*args, **kwargs)
    return wrapper


def check_admin(username, password):
    with get_conn() as conn:
        cur = conn.cursor()
        ok = cur.var(int)
        cur.execute("BEGIN :ok := CASE WHEN exam_pkg.admin_login(:u, :p) THEN 1 ELSE 0 END; END;",
                    ok=ok, u=username, p=password)
        return ok.getvalue() == 1


def run_procedure(name, params):
    """Call a PL/SQL procedure and commit. Returns (True, None) or (False, message)."""
    try:
        with get_conn() as conn:
            conn.cursor().callproc(name, params)
            conn.commit()
        return True, None
    except oracledb.DatabaseError as exc:
        app.logger.warning("DB error in %s: %s", name, exc)
        return False, ora_message(exc)


# ------------------------------------------------------------ student side
def fetch_result(roll_no, dob, exam_id):
    """Uses exam_pkg.get_result_cursor, which checks roll no + DOB + published flag."""
    with get_conn() as conn:
        cur = conn.cursor()
        out = cur.var(oracledb.CURSOR)
        cur.callproc("exam_pkg.get_result_cursor", [roll_no, dob, exam_id, out])
        keys = ["code", "name", "max_marks", "obtained", "result"]
        subjects = [dict(zip(keys, row)) for row in out.getvalue().fetchall()]

        cur.execute(
            """SELECT s.full_name, s.roll_no, s.course, e.exam_name,
                      r.total_marks, r.max_total, r.percentage, r.grade, r.status, r.rank_no
                 FROM results r
                 JOIN students s ON s.student_id = r.student_id
                 JOIN exams    e ON e.exam_id    = r.exam_id
                WHERE r.exam_id = :exam AND s.roll_no = UPPER(TRIM(:roll))""",
            exam=exam_id, roll=roll_no)
        row = cur.fetchone()
    cols = ["full_name", "roll_no", "course", "exam_name", "total_marks",
            "max_total", "percentage", "grade", "status", "rank_no"]
    return {"subjects": subjects, "summary": dict(zip(cols, row))}


@app.route("/", methods=["GET", "POST"])
def index():
    try:
        exams = query("SELECT exam_id, exam_name FROM exams WHERE is_published = 'Y' "
                      "ORDER BY exam_date DESC")
    except oracledb.Error as exc:
        app.logger.error("Cannot reach database: %s", exc)
        return render_template("index.html", exams=[],
                               db_error="Cannot connect to the Oracle database. Check config in README.")
    if request.method == "POST":
        roll_no = request.form.get("roll_no", "").strip()
        try:
            dob = datetime.datetime.strptime(request.form.get("dob", ""), "%Y-%m-%d")
            exam_id = int(request.form.get("exam_id", ""))
        except ValueError:
            flash("Please fill in all fields correctly.", "danger")
            return render_template("index.html", exams=exams)
        try:
            data = fetch_result(roll_no, dob, exam_id)
        except oracledb.DatabaseError as exc:
            flash(ora_message(exc), "danger")
            return render_template("index.html", exams=exams)
        return render_template("result.html", **data)
    return render_template("index.html", exams=exams)


# --------------------------------------------------------------- admin side
@app.route("/admin/login", methods=["GET", "POST"])
def admin_login():
    if request.method == "POST":
        username = request.form.get("username", "")
        password = request.form.get("password", "")
        if check_admin(username, password):
            session["admin"] = username.strip().lower()
            return redirect(url_for("admin_dashboard"))
        flash("Invalid username or password.", "danger")
    return render_template("admin_login.html")


@app.route("/admin/logout", methods=["POST"])
def admin_logout():
    session.pop("admin", None)
    flash("Logged out.", "info")
    return redirect(url_for("index"))


@app.route("/admin")
@admin_required
def admin_dashboard():
    stats = query("SELECT (SELECT COUNT(*) FROM students) AS students, "
                  "(SELECT COUNT(*) FROM subjects) AS subjects, "
                  "(SELECT COUNT(*) FROM exams) AS exams FROM dual", one=True)
    exams = query("""SELECT e.exam_id, e.exam_name, e.semester, e.exam_date, e.is_published,
                            (SELECT COUNT(DISTINCT m.student_id) FROM marks m
                              WHERE m.exam_id = e.exam_id) AS marks_students,
                            (SELECT COUNT(*) FROM results r
                              WHERE r.exam_id = e.exam_id) AS results_count
                       FROM exams e ORDER BY e.exam_date DESC""")
    return render_template("admin_dashboard.html", stats=stats, exams=exams)


@app.route("/admin/students", methods=["GET", "POST"])
@admin_required
def admin_students():
    if request.method == "POST":
        try:
            dob = datetime.datetime.strptime(request.form.get("dob", ""), "%Y-%m-%d")
        except ValueError:
            flash("Invalid date of birth.", "danger")
            return redirect(url_for("admin_students"))
        ok, msg = run_procedure("exam_pkg.add_student", [
            request.form.get("roll_no", ""), request.form.get("full_name", "").strip(),
            request.form.get("email", "").strip() or None, dob,
            request.form.get("course", "BCA").strip() or "BCA"])
        flash("Student added." if ok else msg, "success" if ok else "danger")
        return redirect(url_for("admin_students"))
    students = query("SELECT roll_no, full_name, email, dob, course FROM students ORDER BY roll_no")
    return render_template("admin_students.html", students=students)


@app.route("/admin/exams/add", methods=["POST"])
@admin_required
def admin_add_exam():
    try:
        semester = int(request.form.get("semester", ""))
        exam_date = datetime.datetime.strptime(request.form.get("exam_date", ""), "%Y-%m-%d")
    except ValueError:
        flash("Invalid semester or date.", "danger")
        return redirect(url_for("admin_dashboard"))
    try:
        with get_conn() as conn:
            new_id = conn.cursor().callfunc("exam_pkg.add_exam", int,
                                            [request.form.get("exam_name", "").strip(), semester, exam_date])
            conn.commit()
        flash("Exam created. Now enter the marks.", "success")
        return redirect(url_for("admin_exam", exam_id=new_id))
    except oracledb.DatabaseError as exc:
        flash(ora_message(exc), "danger")
        return redirect(url_for("admin_dashboard"))


@app.route("/admin/exam/<int:exam_id>")
@admin_required
def admin_exam(exam_id):
    exam = query("SELECT exam_id, exam_name, semester, exam_date, is_published "
                 "FROM exams WHERE exam_id = :id", {"id": exam_id}, one=True)
    if not exam:
        abort(404)
    students = query("SELECT roll_no, full_name FROM students ORDER BY roll_no")
    subjects = query("SELECT subject_code, subject_name, max_marks FROM subjects ORDER BY subject_code")
    rows = query("""SELECT s.roll_no, sb.subject_code, m.marks_obtained
                      FROM marks m
                      JOIN students s  ON s.student_id  = m.student_id
                      JOIN subjects sb ON sb.subject_id = m.subject_id
                     WHERE m.exam_id = :id""", {"id": exam_id})
    marks = {(r["roll_no"], r["subject_code"]): r["marks_obtained"] for r in rows}
    results = query("""SELECT r.rank_no, s.roll_no, s.full_name, r.total_marks, r.max_total,
                              r.percentage, r.grade, r.status
                         FROM results r JOIN students s ON s.student_id = r.student_id
                        WHERE r.exam_id = :id ORDER BY r.rank_no, s.roll_no""", {"id": exam_id})
    subject_stats = query("SELECT subject_code, subject_name, appeared, avg_marks, highest, lowest, passed "
                          "FROM v_subject_stats WHERE exam_id = :id ORDER BY subject_code", {"id": exam_id})
    summary = None
    if results:
        passed = sum(1 for r in results if r["status"] == "PASS")
        summary = {"total": len(results), "passed": passed, "failed": len(results) - passed,
                   "pass_pct": round(passed * 100 / len(results), 2),
                   "avg_pct": round(sum(r["percentage"] for r in results) / len(results), 2)}
    return render_template("admin_exam.html", exam=exam, students=students, subjects=subjects,
                           marks=marks, results=results, subject_stats=subject_stats, summary=summary)


@app.route("/admin/exam/<int:exam_id>/marks", methods=["POST"])
@admin_required
def admin_save_marks(exam_id):
    students = query("SELECT roll_no FROM students")
    subjects = query("SELECT subject_code FROM subjects")
    existing = {(r["roll_no"], r["subject_code"]): r["marks_obtained"] for r in query(
        """SELECT s.roll_no, sb.subject_code, m.marks_obtained
             FROM marks m JOIN students s ON s.student_id = m.student_id
             JOIN subjects sb ON sb.subject_id = m.subject_id
            WHERE m.exam_id = :id""", {"id": exam_id})}
    saved = 0
    try:
        with get_conn() as conn:
            cur = conn.cursor()
            for s in students:
                for sb in subjects:
                    key = (s["roll_no"], sb["subject_code"])
                    raw = request.form.get(f"m_{key[0]}_{key[1]}", "").strip()
                    if raw == "":
                        continue
                    value = float(raw)
                    if key in existing and abs(existing[key] - value) < 1e-9:
                        continue                       # unchanged -> skip (keeps audit log clean)
                    cur.callproc("exam_pkg.enter_marks", [exam_id, key[0], key[1], value])
                    saved += 1
            conn.commit()
        flash(f"{saved} mark(s) saved." if saved else "No changes to save.", "success")
    except ValueError:
        flash("Marks must be numbers.", "danger")
    except oracledb.DatabaseError as exc:
        flash(ora_message(exc) + " (nothing was saved)", "danger")
    return redirect(url_for("admin_exam", exam_id=exam_id))


@app.route("/admin/exam/<int:exam_id>/generate", methods=["POST"])
@admin_required
def admin_generate(exam_id):
    ok, msg = run_procedure("exam_pkg.generate_results", [exam_id])
    flash("Results generated." if ok else msg, "success" if ok else "danger")
    return redirect(url_for("admin_exam", exam_id=exam_id))


@app.route("/admin/exam/<int:exam_id>/publish", methods=["POST"])
@admin_required
def admin_publish(exam_id):
    ok, msg = run_procedure("exam_pkg.publish_results", [exam_id])
    flash("Results published. Students can now view them." if ok else msg,
          "success" if ok else "danger")
    return redirect(url_for("admin_exam", exam_id=exam_id))


if __name__ == "__main__":
    app.run(debug=True)
