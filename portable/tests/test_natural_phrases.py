import unittest
from jarvis_core import parse,Intent
class NaturalPhraseRegression(unittest.TestCase):
    def test_quote_never_open(self):
        for phrase in ('«открой Safari»','"закрой Firefox"','“включи музыку”'):
            self.assertEqual(parse('Джарвис '+phrase,True).kind,'chat')
    def test_more_phrases(self):
        for phrase,kind,value in [('відкрий Telegram будь ласка','open','telegram'),('мне бы хотелось открыть калькулятор','open','калькулятор'),('перекинь меня в Telegram','open','telegram'),('заверши программу Telegram','close','telegram'),('новая вкладка YouTube','tab_open','https://www.youtube.com/'),('включи мой любимый трек Test Song','favorite_track','Test Song'),('включи композицию под названием Test Song из избранных песен','favorite_track','Test Song'),('поставь таймер на одну минуту пожалуйста','timer','60'),('засеки мне 30 секунд','timer','30'),('сохрани заметку Купить молоко','note','Купить молоко')]:
            self.assertEqual(parse('Джарвис '+phrase,True),Intent(kind,value),phrase)
if __name__=='__main__':unittest.main()
