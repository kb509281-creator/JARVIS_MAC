import tempfile,unittest
from pathlib import Path
from unittest.mock import patch
from jarvis_core import parse,Jarvis,State,Intent
class TimerIntentTests(unittest.TestCase):
    def test_examples(self):
        for phrase,seconds in [('поставь таймер на 5 минут',300),('поставь 2 минуты таймер',120),('засеки десять секунд',10),('таймер на полчаса',1800),('таймер на полминуты',30),('постав таймер на п’ять хвилин',300),('set a timer for five minutes',300),('start timer for 1 hour',3600),('таймер на 86400 секунд',86400)]:
            self.assertEqual(parse('Джарвис '+phrase,True),Intent('timer',str(seconds)),phrase)
    def test_invalid_never_executes(self):
        for phrase in ('таймер на -5 секунд','таймер на 1.5 минуты','таймер на 0 минут','таймер на 25 часов','таймер на 5 минут и открой Safari','таймер на ъ минут','таймер на 1 минуту потом закрой браузер'):
            self.assertNotEqual(parse(phrase).kind,'timer',phrase)
        for phrase in ('как поставить таймер на 5 минут','не ставь таймер на 5 минут','обсуждаем таймер на 5 минут','цитата таймер на 5 минут'):
            self.assertNotEqual(parse(phrase).kind,'timer',phrase)
    def test_countdown_cancel_and_tick(self):
        with tempfile.TemporaryDirectory() as td:
            j=Jarvis(State(Path(td)/'state.json'))
            with patch('jarvis_core.time.monotonic',return_value=100):
                self.assertIn('запущен',j.handle('таймер на 5 секунд'))
            with patch('jarvis_core.time.monotonic',return_value=102):
                self.assertIn('3 сек',j.handle('сколько осталось на таймере'))
                self.assertEqual(j.tick(),[])
            with patch('jarvis_core.time.monotonic',return_value=105):
                self.assertEqual(j.tick(),['Время вышло!']);self.assertEqual(j.tick(),[])
                j.handle('таймер на 5 секунд');j.handle('отмени таймер')
            with patch('jarvis_core.time.monotonic',return_value=111):
                self.assertEqual(j.tick(),[])
    def test_cancel_does_not_cancel_reminders(self):
        with tempfile.TemporaryDirectory() as td:
            j=Jarvis(State(Path(td)/'state.json'))
            j.handle('напомни через 5 минут Проверить заказ');j.handle('таймер на 5 секунд');j.handle('отмени таймер')
            self.assertEqual(len(j.state.reminders),1)
if __name__=='__main__':unittest.main()
