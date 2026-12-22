import importlib.util
import unittest
from pathlib import Path

path = Path(__file__).resolve().parents[1]/"server"/"matjari_router"/"knowledge.py"
spec = importlib.util.spec_from_file_location("guide_ar",path)
guide = importlib.util.module_from_spec(spec)
spec.loader.exec_module(guide)


class GuideTest(unittest.TestCase):
    def test_all_articles(self):
        for article, keys in guide.index():
            with self.subTest(topic=article["id"]):
                result = guide.answer("كيف "+keys[0])
                self.assertIsNotNone(result)
                self.assertIn(article["answer"],result["text"])
                self.assertIn(article["source"],result["text"])
                self.assertLessEqual(len(result["text"]),600)
                self.assertEqual(result["actions"],[])
                self.assertEqual(result["fields"],[])
                self.assertIsNone(result["panel"])

    def test_questions(self):
        for query, expected in [
            ("كيف أسوي فاتوره؟","مسودة فاتورة"),
            ("كيف أُغَيِّر الوحدة؟","المس اسم الصنف"),
            ("كيف أشتري بالكرتون وأبيع بالحبة؟","وحدات القياس"),
            ("وين ألقى تاريخ الصلاحية","تواريخ الصلاحية"),
            ("كيف أضيف خصم في الفاتورة؟","مبلغ الخصم"),
            ("طريقة جرد المخزون","الجرد الفعلي"),
            ("كيف أعمل فاتورة مورد؟","بنود الشراء"),
            ("كيف أفتح فاتورة نقطة البيع؟","العميل المسجّل"),
        ]:
            with self.subTest(query=query):
                self.assertIn(expected,guide.answer(query)["text"])

    def test_leave_live_queries_alone(self):
        for query in [None,{},[], "", "س"*501,"أعطني واحد عصير","كم عليّ؟","كم سعر عصير؟",
                      "كيف أشوف رصيدي اليوم؟","كيف أفتح فاتورة ١٢؟","أظهر فواتيري",
                      "اعرض ديون العملاء","كيف أرسل فاتورة؟","كيف الطقس؟","افتح الفاتورة"]:
            self.assertIsNone(guide.answer(query),query)


if __name__=="__main__":
    unittest.main()
