"""Oracle connection helpers (python-oracledb runs in 'thin' mode: no Oracle Client needed)."""
import os
import re
from contextlib import contextmanager

import oracledb

DB_USER = os.environ.get("DB_USER", "exam_admin")
DB_PASSWORD = os.environ.get("DB_PASSWORD", "ExamPass123")
DB_DSN = os.environ.get("DB_DSN", "localhost:1521/FREEPDB1")   # use localhost:1521/FREEPDB1 for Oracle Free

_pool = None


def pool():
    global _pool
    if _pool is None:
        _pool = oracledb.create_pool(user=DB_USER, password=DB_PASSWORD, dsn=DB_DSN,
                                     min=1, max=5, increment=1)
    return _pool


@contextmanager
def get_conn():
    conn = pool().acquire()
    try:
        yield conn
    finally:
        conn.close()          # returns the connection to the pool (uncommitted work is rolled back)


def query(sql, params=None, one=False):
    """Run a SELECT and return a list of dicts (lower-case keys), or a single dict when one=True."""
    with get_conn() as conn:
        cur = conn.cursor()
        cur.execute(sql, params or {})
        cols = [c[0].lower() for c in cur.description]
        cur.rowfactory = lambda *args: dict(zip(cols, args))
        rows = cur.fetchmany(1) if one else cur.fetchall()
    if one:
        return rows[0] if rows else None
    return rows


def ora_message(exc):
    """Turn an Oracle error into a user-friendly message.
    Our PL/SQL raises ORA-20001 ... ORA-20999; those texts are safe to show."""
    text = str(exc)
    m = re.search(r"ORA-20\d{3}: (.*)", text)
    if m:
        return m.group(1).strip()
    return "Database error. Please try again or contact the administrator."
