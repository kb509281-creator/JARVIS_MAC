import datetime as dt
import tempfile
import threading
import unittest
from pathlib import Path
import sys
import urllib.parse
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from jarvis_core import Jarvis, State, Intent, parse, news_today, telegram_link

class RouterTests(unittest.TestCase):
    def test_normal_question(self):
        self.assertEqual(parse("Джарвис, почему небо голубое?", True), Intent("chat", "почему небо голубое?"))
    def test_wake_guard(self):
        self.assertEqual(parse("закрой Сафари", True).kind, "ignore")
        self.assertEqual(parse("эй, Джарвис, можешь закрыть Safari?", True).kind, "close")
    def test_distinct_tabs(self):
        self.assertEqual(parse("закрой третью вкладку").kind, "tab")
        self.assertEqual(parse("закрой вкладку YouTube").kind, "tab")
        self.assertEqual(parse("не закрывай вкладку").kind, "chat")
    def test_news_music(self):
        self.assertEqual(parse("новости Украины").kind, "news")
        self.assertEqual(parse("найди музыку для отдыха").kind, "music")
    def test_modes(self):
        self.assertEqual(parse("тихий режим"), Intent("mode", "quiet"))
        self.assertEqual(parse("включи режим работы"), Intent("mode", "work"))
    def test_music_fresh(self):
        self.assertEqual(parse("Джарвис открой в Apple Music любимые песни").kind, "favorites")
        self.assertEqual(parse("включи песню Hands Up"),Intent("music","Hands Up"))
        self.assertEqual(parse("Джарвис давай по работаем"),Intent("mode","work"))
        self.assertEqual(parse("Джарвис помолчи"),Intent("mode","quiet"))
    def test_music_repeated_context(self):
        for phrase in ("открой, пожалуйста, в Apple Music любимые песни", "включи любимые треки", "покажи избранные треки"):
            self.assertEqual(parse(phrase).kind, "favorites")
        for title in ("Hands Up", "Фары", "Оружие"):
            self.assertEqual(parse(f"включи песню {title} в Apple Music"), Intent("music",title))
        self.assertEqual(parse("закрой приложение Telegram"), Intent("close","telegram"))
    def test_message_keeps_case(self):
        r = parse("Джарвис, напиши в Телеграме @exact_name: Привет! Как дела?")
        self.assertEqual(r, Intent("telegram", "@exact_name: Привет! Как дела?"))

class CoreTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "state.json"
        self.opened = []
        self.j = Jarvis(State(self.path), open_url=lambda url: self.opened.append(url) or True)
    def tearDown(self):
        self.tmp.cleanup()
    def test_stored_note_mode(self):
        self.j.handle("запомни Купить молоко")
        self.j.handle("тихий режим")
        s = State(self.path)
        self.assertEqual(s.notes, ["Купить молоко"])
        self.assertEqual(s.mode, "quiet")
    def test_reminder(self):
        self.j.handle("напомни через 5 минут Проверить заказ")
        due = self.j.state.reminders[0]["due"]
        self.assertEqual(self.j.tick(due - 1), [])
        self.assertEqual(self.j.tick(due + 1), ["Проверить заказ"])
        self.assertEqual(State(self.path).reminders, [])
    def test_exact_recipient_draft(self):
        self.j.handle("запомни контакт Мама @exact_name")
        self.j.handle("напиши в Телеграме")
        self.assertIn("не угадываю", self.j.handle("Ма").lower())
        self.assertIn("@exact_name", self.j.handle("Мама"))
        preview = self.j.handle("Привет! Нужно поговорить.")
        self.assertIn("Привет!", preview)
        self.assertEqual(self.opened, [])
        self.j.handle("открой черновик")
        self.assertEqual(self.opened, [telegram_link("exact_name", "Привет! Нужно поговорить.")])
    def test_followup_preserves_text_beginning_with_wake(self):
        self.j.handle("напиши в телеграме @exact_name")
        self.j.handle("Джарвис — это название программы.")
        self.assertEqual(self.j.draft, ("exact_name", "Джарвис — это название программы."))
    def test_message_stop(self):
        self.j.handle("напиши в телеграме @exact_name")
        self.j.handle("Стоп")
        self.assertIsNone(self.j.pending_recipient)
        self.assertEqual(self.opened, [])
    def test_close_tab_no_side_effect(self):
        self.assertIn("подключи расширение", self.j.handle("закрой вторую вкладку"))
        self.assertEqual(self.opened, [])
    def test_open_browser(self):
        self.j.handle("открой браузер")
        self.assertEqual(self.opened, ["https://www.google.com/"])
    def test_music_no_play(self):
        self.assertIn("music.apple.com/search", self.j.handle("найди музыку для отдыха"))
        self.assertEqual(len(self.opened), 1)
        self.assertIn("music.apple.com/search",self.opened[0])
    def test_favorite_playlist_exact(self):
        link="https://music.apple.com/library/playlist/p.example"
        self.assertIn("Сохранил",self.j.handle("запомни любимые песни "+link))
        self.j.handle("открой любимые песни")
        self.assertEqual(self.opened,[link])
        self.assertEqual(State(self.path).favorite_playlist,link)
        self.assertIn("Укажи ссылку",self.j.handle("запомни любимые песни https://music.apple.com.evil.example/playlist/p.example"))
    def test_tab_url_keeps_case_and_query(self):
        intent=parse("открой новую вкладку https://example.com/AbC?q=Test")
        self.assertEqual(intent,Intent("tab_open","https://example.com/AbC?q=Test"))
    def test_stop_cancels(self):
        event = threading.Event()
        self.j.handle("стоп", event)
        self.assertTrue(event.is_set())
    def test_pre_cancel(self):
        event = threading.Event()
        event.set()
        self.assertEqual(self.j.handle("открой браузер", event), "")
        self.assertEqual(self.opened, [])
    def test_link_encoding(self):
        u = urllib.parse.urlsplit(telegram_link("exact_name", "Привет & ? +"))
        self.assertEqual(urllib.parse.parse_qs(u.query), {"text": ["Привет & ? +"]})
        with self.assertRaises(ValueError):
            telegram_link("../invalid", "text")
    def test_news_dates_and_domains(self):
        xml = """<rss><channel>
        <item><title>Економічні новини</title><link>https://www.pravda.com.ua/news/1/</link><pubDate>Fri, 25 Dec 2026 10:00:00 +0200</pubDate></item>
        <item><title>Вчора</title><link>https://www.pravda.com.ua/news/2/</link><pubDate>Thu, 24 Dec 2026 10:00:00 +0200</pubDate></item>
        <item><title>Чужа сторінка</title><link>https://example.com/</link><pubDate>Fri, 25 Dec 2026 10:00:00 +0200</pubDate></item>
        <item><title>Новини про вибух</title><link>https://www.pravda.com.ua/news/3/</link><pubDate>Fri, 25 Dec 2026 10:00:00 +0200</pubDate></item>
        </channel></rss>"""
        now = dt.datetime(2026, 12, 25, 12, tzinfo=dt.timezone.utc)
        self.assertEqual(news_today(xml.encode(), now), [("Економічні новини", "https://www.pravda.com.ua/news/1/")])

if __name__ == "__main__":
    unittest.main()
