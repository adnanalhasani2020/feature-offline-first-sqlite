from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV26Test(unittest.TestCase):
    def test_crm_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,26):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO crm_team(id,name,company_id,use_leads) VALUES(1,'Sales',1,1),(2,'Retail',1,1);
                INSERT INTO crm_stage(id,name,is_won) VALUES(1,'Qualified',0),(2,'Won',1);
                INSERT INTO crm_stage_team_rel VALUES(1,1),(1,2);
                INSERT INTO crm_lost_reason(id,name) VALUES(1,'Price');
                INSERT INTO crm_tag(id,name) VALUES(1,'Wholesale');
                INSERT INTO utm_source(id,name) VALUES(1,'Website');
                INSERT INTO crm_lead(id,name,company_id,team_id,stage_id,type,expected_revenue,probability,won_status,source_id,fetched_at)
                    VALUES(1,'Opportunity',1,1,1,'opportunity','100.50','25','pending',1,'2026-12-08');
                INSERT INTO crm_tag_rel VALUES(1,1);
            """)
            self.assertEqual(db.execute('SELECT count(*) FROM crm_stage_team_rel WHERE left_id=1').fetchone(), (2,))
            self.assertEqual(db.execute('SELECT expected_revenue,won_status FROM crm_lead').fetchone(), ('100.50','pending'))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (26,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
