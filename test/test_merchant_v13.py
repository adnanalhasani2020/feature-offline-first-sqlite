from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV13Test(unittest.TestCase):
    def test_attachment_media_tags_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,13):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO product_template(id,name) VALUES(1,'Tea');
                INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
                INSERT INTO ir_attachment(id,name,res_model,res_id,type,file_size,fetched_at)
                    VALUES(1,'Guide','product.template',1,'binary',100,'2026-12-08');
                INSERT INTO product_document(id,ir_attachment_id) VALUES(1,1);
                INSERT INTO attachment_local_cache(attachment_id,local_key,byte_count,fetched_at)
                    VALUES(1,'local-key',100,'2026-12-08');
                INSERT INTO product_image(id,name,product_tmpl_id,type) VALUES(1,'Front',1,'primary');
                INSERT INTO product_image_local_cache VALUES(1,NULL,'2026-12-08',NULL);
                INSERT INTO product_tag(id,name) VALUES(1,'Tea');
                INSERT INTO product_tag_product_template_rel VALUES(1,1);
                INSERT INTO product_tag_product_product_rel VALUES(1,1);
            """)
            self.assertEqual(db.execute('SELECT name FROM ir_attachment JOIN product_document ON ir_attachment.id=product_document.ir_attachment_id').fetchone(), ('Guide',))
            db.execute('DELETE FROM ir_attachment WHERE id=1')
            self.assertEqual(db.execute('SELECT count(*) FROM attachment_local_cache').fetchone(), (0,))
            self.assertEqual(db.execute('SELECT count(*) FROM product_document').fetchone(), (0,))
            db.commit()
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (13,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript((ASSETS / 'migrate_v12_to_v13.sql').read_text())
