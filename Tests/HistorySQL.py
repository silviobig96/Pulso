"""Run the same SQL statements as the native store with a temporary database."""
import pathlib
import re
import sqlite3

text = (pathlib.Path(__file__).resolve().parents[1] / "Sources/History.swift").read_text()
commands = re.findall(r'(?:execute|statement)\("([^"\n]*)"\)', text)
db = sqlite3.connect(":memory:", isolation_level=None)
for sql in commands:
    if sql.startswith(("CREATE", "PRAGMA")):
        db.execute(sql)
days, apps = [q for q in commands if q.startswith("INSERT")]
db.execute("BEGIN IMMEDIATE")
for day in (1, 2, 91):
    for peak in (45, 50):
        db.execute(days, (day, 20, 0.25, peak, 1000, 20, 55))
        db.execute(apps, (day, "Mi app ' + ,", 0.1))
for sql in commands:
    if sql.startswith("DELETE"):
        db.execute(sql.replace(r"\(d.day-89)", "2"))
db.execute("COMMIT")
select = [sql.replace(r"\(today-89)", "2").replace(r"\(today)", "91")
          for sql in commands if sql.startswith("SELECT")]
assert db.execute(select[0]).fetchall() == [(d,40,0.5,50,2000,40,55) for d in (91,2)]
assert db.execute(select[1]).fetchall() == [(d,"Mi app ' + ,",0.2) for d in (91,2)]
assert db.execute("SELECT count(*) FROM apps").fetchone() == (2,)
assert db.execute("SELECT count(*) FROM days").fetchone() == (2,)
db.close()
print("SQLite · acumulación, consultas y retención verificadas")
