#!/usr/bin/env python3
"""Synthetic host SQLite probe for the budget month lookup. No user data."""

from datetime import date, timedelta
from statistics import median
import sqlite3
import time


OLD = """SELECT category_id, SUM(amount_minor) FROM transaction_log
         WHERE type = 'expense' AND strftime('%Y-%m', date) = ?
         GROUP BY category_id"""
NEW = """SELECT category_id, SUM(amount_minor) FROM transaction_log
         WHERE type = 'expense' AND date >= ? AND date < ?
         GROUP BY category_id"""


def timed(db, sql, args):
    samples = []
    for _ in range(5):
        start = time.perf_counter_ns()
        rows = db.execute(sql, args).fetchall()
        samples.append((time.perf_counter_ns() - start) / 1_000_000)
    return rows, median(samples)


print("rows,old_ms,new_ms,matching_totals,old_plan,new_plan")
for count in (100, 1_000, 5_000, 10_000, 50_000, 100_000):
    db = sqlite3.connect(":memory:")
    db.execute("""CREATE TABLE transaction_log (
        id INTEGER PRIMARY KEY, account_id INTEGER, category_id INTEGER,
        type TEXT, date TEXT, amount_minor INTEGER)""")
    base = date(2020, 1, 1)
    db.executemany(
        "INSERT INTO transaction_log VALUES (?, ?, ?, ?, ?, ?)",
        ((i + 1, i % 8 + 1, i % 24 + 1,
          "expense" if i % 3 else "income",
          (base + timedelta(days=i % 2557)).isoformat(),
          100 + i % 9000) for i in range(count)),
    )
    db.execute("CREATE INDEX transaction_log_date ON transaction_log(date)")
    old_args = ("2026-12",)
    new_args = ("2026-12-01", "2027-01-01")
    old_rows, old_ms = timed(db, OLD, old_args)
    new_rows, new_ms = timed(db, NEW, new_args)
    old_plan = ";".join(row[3] for row in db.execute("EXPLAIN QUERY PLAN " + OLD, old_args))
    new_plan = ";".join(row[3] for row in db.execute("EXPLAIN QUERY PLAN " + NEW, new_args))
    print(f"{count},{old_ms:.3f},{new_ms:.3f},{old_rows == new_rows},"
          f'"{old_plan}","{new_plan}"')
    db.close()
