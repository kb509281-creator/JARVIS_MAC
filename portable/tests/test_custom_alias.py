import tempfile,unittest,json
from pathlib import Path
from unittest.mock import patch
from jarvis_core import Jarvis,State,parse
class AliasTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.path=Path(self.tmp.name)/"state.json";self.urls=[]
        self.j=Jarvis(State(self.path),lambda u:self.urls.append(u) or True)
    def tearDown(self):self.tmp.cleanup()
    def test_teach_no_execution_persist_and_run(self):
        self.assertIn("Запомнил",self.j.handle("запомни команду Фокус означает таймер на 5 минут"))
        self.assertIsNone(self.j.timer_deadline)
        j=Jarvis(State(self.path));self.assertIn("Фокус".lower(),j.handle("мои команды"))
        self.assertIn("300 сек",j.handle("выполни команду Фокус"))
        self.assertIsNotNone(j.timer_deadline)
        self.assertIn("Забыл",j.handle("забудь команду Фокус"))
        self.assertIn("Не нашёл",j.handle("выполни команду Фокус"))
    def test_deny_unsafe_catalog(self):
        for command in ["закрой Firefox","напиши в Телеграме @victim привет","открой /bin/bash","открой терминал","открой https://example.com","таймер на -5 минут","посмотри на экран","выполни команду другая","открой Telegram и ChatGPT","найди файл паспорт","таймер на 1.5 минуты"]:
            self.assertEqual(parse("запомни команду Тест означает "+command).kind,"alias_invalid",command)
        self.assertEqual(self.j.state.aliases,{})
    def test_no_model_can_create(self):
        with patch.object(self.j.ai,"chat",return_value=("command","запомни команду Тест означает дата")):
            self.j.handle("мне хочется научить тебя")
        self.assertEqual(self.j.state.aliases,{})
    def test_no_silent_overwrite(self):
        self.j.handle("запомни команду Фокус означает дата")
        self.assertIn("уже есть",self.j.handle("запомни команду Фокус означает время"))
        self.assertEqual(self.j.state.aliases["фокус"],"дата")
    def test_tampered_state_rejected(self):
        self.path.write_text(json.dumps({"aliases":{"bad":"закрой Safari","loop":"выполни команду loop","safe":"таймер на 5 секунд"}}))
        state=State(self.path);self.assertEqual(state.aliases,{"safe":"таймер на 5 секунд"})
    def test_open_alias_only_on_invocation(self):
        self.j.handle("запомни команду Браузик означает открой браузер")
        self.assertEqual(self.urls,[])
        self.j.handle("выполни команду Браузик");self.assertEqual(len(self.urls),1)
if __name__=="__main__":unittest.main()
