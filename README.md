# Online Exam Result System (Web) - Flask + Oracle PL/SQL

A web application. All result logic (grades, pass/fail, rank, publishing,
validation) lives in the Oracle PL/SQL package `exam_pkg`; Flask only shows
pages and calls the package.

**Student portal:** pick exam -> roll no + date of birth -> printable marksheet.
**Admin portal:** login, add students, create exams, enter marks in a grid,
generate results, publish, see result sheet + subject-wise analysis.

## Requirements
- Oracle Database 12c+ (XE 21c / Free 23ai, free)
- Python 3.9+
- VS Code (+ extensions "Python" and "Oracle SQL Developer Extension for VS Code")

## Folder structure
```
online_exam_result_web/
├── app.py               <- Flask routes
├── db.py                <- Oracle connection pool (python-oracledb, thin mode)
├── requirements.txt
├── templates/           <- HTML pages (Bootstrap 5)
├── static/style.css
├── run_all.sql          <- runs all SQL scripts (SQLcl)
└── sql/                 <- Oracle tables, triggers, PL/SQL package, views, data
```

## Setup in VS Code

### 1. Database (once)
1. Install Oracle XE 21c and note the SYSTEM password (service name `XEPDB1`;
   for Oracle Free use `FREEPDB1`).
2. In VS Code open this folder (File -> Open Folder).
3. Create an Oracle connection as `SYSTEM` (localhost, 1521, service `XEPDB1`),
   open `sql/01_create_user.sql` and click **Run Script**.
4. Create a second connection: user `exam_admin`, password `ExamPass123`.
5. With that connection run, in order, using **Run Script**:
   `02_tables.sql`, `03_triggers.sql`, `04_package.sql`, `05_views.sql`, `06_sample_data.sql`
   (`07_demo.sql` is optional: it generates + publishes results from SQL.)

   Or with SQLcl in the terminal:
   `sql exam_admin/ExamPass123@localhost:1521/XEPDB1 @run_all.sql`

### 2. Python environment (VS Code terminal: Ctrl+`)
```
python -m venv venv
venv\Scripts\activate          (Windows)   |   source venv/bin/activate  (Linux/Mac)
pip install -r requirements.txt
```
Select the interpreter: Ctrl+Shift+P -> "Python: Select Interpreter" -> venv.

### 3. Configure (only if your values differ from the defaults)
Defaults: user `exam_admin`, password `ExamPass123`, DSN `localhost:1521/XEPDB1`.
```
# Windows PowerShell
$env:DB_DSN="localhost:1521/FREEPDB1"
$env:DB_PASSWORD="YourPassword"
$env:SECRET_KEY="any-long-random-text"
# Linux / Mac
export DB_DSN=localhost:1521/FREEPDB1
```

### 4. Run
```
python app.py
```
Open http://127.0.0.1:5000

## First-time walkthrough
1. Go to **Admin** -> login `admin` / `Admin@123`.
2. Dashboard -> **Manage** the exam "BCA Semester 1 - End Term 2026".
3. Click **Generate Results**, check the result sheet, then **Publish**.
4. Open the home page (Check Result), choose the exam and enter
   Roll No `BCA2026003` and DOB `2005-11-02` to see the marksheet.
5. Try a wrong DOB, or check before publishing, to see the validation errors.

Sample students are BCA2026001 .. BCA2026010 (DOBs are in `sql/06_sample_data.sql`).

## Security notes (for a real deployment)
- Change `SECRET_KEY`, the `exam_admin` password and the default admin password.
- Run behind HTTPS with a production server (e.g. `waitress` on Windows, `gunicorn` on Linux), not `debug=True`.
- Admin passwords use unsalted SHA-256 (fine for a college demo; use bcrypt/argon2 in production).
- Forms are CSRF-protected; add rate limiting to the student lookup if exposed publicly.

## Troubleshooting
| Problem | Fix |
|---|---|
| "Cannot connect to the Oracle database" | Check the DB is running and `DB_DSN` (XEPDB1 vs FREEPDB1) |
| ORA-01017 invalid username/password | Check `DB_PASSWORD` (default `ExamPass123`) |
| DPY-6005 / ORA-12541 | Listener not running / wrong port |
| No exams on the home page | Results must be **published** first |
| ORA-04063 package body has errors | Re-run `04_package.sql` and read the `SHOW ERRORS` output |
