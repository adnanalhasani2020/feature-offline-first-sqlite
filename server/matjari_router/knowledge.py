"""Offline Arabic help for the two chat routes. Never reads or writes business records."""
import json
import re
from functools import lru_cache
from pathlib import Path

_TRANSLATE = str.maketrans("أإآٱىة", "اااايه")
_HELP = re.compile(r"^(?:لو سمحت |ممكن |من فضلك )?(?:كيف|كيفيه|كيفاش|طريقه|اشرح|اشرحلي|علمني|ساعدني|وين|فين|اين|ايش يعني|ما هو|ما هي|ما الفرق|دليل|شرح|خطوات|ماهي|وش يعني|ما معني|اريد اعرف كيف|اشتي اعرف كيف)\b")
_LIVE = re.compile(r"\b(?:كم|باقي|سعر اليوم|بكم|رصيدي|ديوني|حسابي|مبيعات|ربحي|ارباح|فواتيري|عندي|متوفر|موجود|يوم|الان|امس|سعره|سعرها|اطلب|اعطني|هات|اشتري لي|نفذ|اعرض|ارسل|سدد|احفظ)\b")


def normalize(value):
    text = re.sub(r"[\u064b-\u065fـ]", "", value.translate(_TRANSLATE))
    words = re.findall(r"[ء-ي]+", text)
    return " ".join(w[2:] if w.startswith("ال") and len(w)>3 and w!="الان" else w for w in words)


@lru_cache(maxsize=1)
def index():
    raw = Path(__file__).with_name("knowledge_ar.json").read_text(encoding="utf-8")
    articles = json.loads(raw)["articles"]
    return tuple((article, tuple(normalize(k) for k in article["keywords"].split("|")))
                 for article in articles)


def answer(text):
    if not isinstance(text, str) or not text.strip() or len(text)>500 or re.search(r"\d",text):
        return None
    q = normalize(text)
    if not _HELP.match(q) or _LIVE.search(q) or re.search(r"\b(?:سعر|رصيد|ديون) (?:صنف|منتج|عصير|عميل)\b", q):
        return None
    if q in {"دليل", "دليل متجري", "ساعدني"}:
        return {"text":"اسألني مثلًا «كيف أعمل فاتورة؟» أو «كيف أجرد المخزون؟» أو «كيف أغيّر الوحدة؟».",
                "fields":[], "actions":[], "panel":None}
    candidates = []
    for article, keys in index():
        matches = [key for key in keys if " "+key+" " in " "+q+" "]
        if matches:
            candidates.append((max(len(key.split()) for key in matches), article))
    if not candidates:
        return None
    strength = max(score for score, _ in candidates)
    best = [doc for score, doc in candidates if score==strength]
    if len(best)>1:
        specific = [doc for doc in best if doc["id"]!="invoice"]
        if len(specific)!=1:
            return None
        best = specific
    doc = best[0]
    source = doc["source"]
    if source.startswith("https://"):
        source = "أودو 20 · ملخص بتصرف (CC BY-SA 4.0)\n"+source
    body = doc["title"]+"\n"+doc["answer"]+"\n\nالمصدر: "+source
    if len(body)>600:
        return None
    return {"text":body, "fields":[], "actions":[], "panel":None}
