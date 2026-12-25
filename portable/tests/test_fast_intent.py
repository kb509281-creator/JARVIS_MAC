import unittest
from fast_intent import predict
from jarvis_core import parse,Intent
class FastIntentTest(unittest.TestCase):
    def test_only_readonly(self):
        for phrase in ['открой telegram','закрой safari','поставь время на завтра','напиши привет','проверь систему и удали файлы','«который час»','не говори который час','что ты умеешь в фотошопе','текущую дату запомни','quote what time is it','сколько часов длится поездка','сегодня дата в документе неверная','зачем нужна диагностика компьютера','диагностика системы охлаждения автомобиля','диагностика ноутбука ремонт цена','my current time zone is what','котра година у фільмі']:
            self.assertIsNone(predict(phrase),phrase)
    def test_known(self):
        for phrase,kind in [('скажи мне текущее время','clock'),('дата сегодня','date'),('проведи диагностику системы','diagnostics'),('что ты умеешь','help')]:
            self.assertEqual(predict(phrase),kind,phrase)
    def test_app_paraphrases(self):
        for phrase,intent in [('Джарвис зайди в Telegram',Intent('open','telegram')),('Джарвис открой-ка Safari',Intent('open','safari')),('Джарвис мне бы закрыть Firefox',Intent('close','firefox')),('Джарвис закрий додаток Discord',Intent('close','discord')),('Jarvis launch calculator',Intent('open','calculator')),('Джарвис повернись',Intent('chat','повернись'))]:
            self.assertEqual(parse(phrase,True),intent,phrase)
    def test_voice_wake(self):
        self.assertEqual(parse('скажи мне текущее время',True).kind,'ignore')
if __name__=='__main__':unittest.main()
