import tempfile,unittest
from pathlib import Path
from unittest.mock import patch
from jarvis_core import Jarvis,State,parse,explicit_chat_only
class DialogueSafety(unittest.TestCase):
    def test_inferred_command_is_not_permission(self):
        with tempfile.TemporaryDirectory() as td:
            j=Jarvis(State(Path(td)/'state.json'))
            with patch.object(j.ai,'chat',return_value=('command','закрой Firefox')),patch('jarvis_core.close_app') as close:
                for phrase in ('Как закрыть браузер?','Я передумал, не закрывай Safari','Если скажу «закрой Firefox», что случится?','Не включай музыку, я занят'):
                    j.handle(phrase)
                close.assert_not_called()
    def test_readonly_inference_does_not_override_prohibition(self):
        with tempfile.TemporaryDirectory() as td:
            j=Jarvis(State(Path(td)/'state.json'))
            with patch.object(j.ai,'chat',return_value=('command','который час')):
                self.assertNotIn('Сейчас',j.handle('Я передумал, не говори время'))
    def test_screen_help_is_explicit(self):
        self.assertEqual(parse('Проверь, правильно ли я здесь делаю').kind,'screen_help')
        self.assertTrue(explicit_chat_only('Если скажу «закрой Safari», что случится?'))
    def test_courtesy_in_payload(self):
        self.assertEqual(parse('напиши в Телеграме @example_user: Привет, пожалуйста, ответь.').value,'@example_user: Привет, пожалуйста, ответь.')
        self.assertEqual(parse('запиши Пожалуйста, не забудь книгу').value,'Пожалуйста, не забудь книгу')
if __name__=='__main__':unittest.main()
