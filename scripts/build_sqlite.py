"""Build a clean SQLite template only after verifying the full migration chain."""
import argparse
import json
import sqlite3
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets" / "database"
LATEST = 28

def verify(db, version):
    assert db.execute("PRAGMA user_version").fetchone() == (version,)
    assert db.execute("PRAGMA integrity_check").fetchall() == [("ok",)]
    assert db.execute("PRAGMA foreign_key_check").fetchall() == []
    assert db.execute("PRAGMA foreign_keys").fetchone() == (1,)

def upgrade(db, start):
    for v in range(start, LATEST):
        try:
            db.executescript((ASSETS / f"migrate_v{v}_to_v{v+1}.sql").read_text())
            verify(db, v+1)
        except BaseException:
            db.rollback()
            raise

def schema(db):
    return db.execute("SELECT type,name,sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type,name").fetchall()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=ROOT / "build" / "matjari_v28.sqlite3")
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists():
        raise FileExistsError(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as td:
        temp = Path(td) / "candidate.sqlite3"
        db = sqlite3.connect(temp)
        try:
            db.executescript((ASSETS / "schema_v1.sql").read_text())
            verify(db, 1)
            upgrade(db, 1)
            expected = schema(db)
            with sqlite3.connect(":memory:") as upgraded:
                with sqlite3.connect((ROOT / "database" / "matjari_v7.sqlite3").as_uri()+"?mode=ro", uri=True) as seed:
                    seed.backup(upgraded)
                upgraded.execute("PRAGMA foreign_keys=ON")
                verify(upgraded, 7)
                upgrade(upgraded, 7)
                assert schema(upgraded) == expected, "Fresh and upgraded schema differ"
            tables = [r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name")]
            for table in tables:
                quoted = '"' + table.replace('"', '""') + '"'
                assert db.execute(f"SELECT count(*) FROM {quoted}").fetchone() == (0,), table
            verify(db, LATEST)
            print(json.dumps({"version":LATEST,"tables":len(tables),"sqlite":sqlite3.sqlite_version,"integrity":"ok","foreign_keys":"ok","fresh_upgrade_match":True}))
        finally:
            db.close()
        temp.replace(output)

if __name__ == "__main__":
    main()
