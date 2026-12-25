import tempfile,unittest
from unittest.mock import Mock
from pathlib import Path
from jarvis_core import parse,Intent,Jarvis,State
class TabParaphrases(unittest.TestCase):
    def test_exact_paraphrases(self):
        for phrase,kind in [('переключись на вкладку YouTube','tab'),('перейди на вторую вкладку','tab'),('покажи вкладку с расписанием','tab'),('закрий вкладку YouTube','tab'),('switch to tab YouTube','tab'),('open a new tab with https://example.com/AbC','tab_open'),('создай новую вкладку GitHub','tab_open')]:
            self.assertEqual(parse(phrase).kind,kind,phrase)
    def test_ambiguity_no_action(self):
        with tempfile.TemporaryDirectory() as td:
            j=Jarvis(State(Path(td)/'state.json'));j.browser_bridge=Mock()
            for phrase in ('закрой все вкладки','закрой вкладку YouTube и GitHub','close tab YouTube and GitHub','закрой вкладку','открой новую вкладку неизвестную'):
                self.assertIn("Назови",j.handle(phrase),phrase)
            j.browser_bridge.execute.assert_not_called()
    def test_bridge_routes_exactly(self):
        with tempfile.TemporaryDirectory() as td:
            j=Jarvis(State(Path(td)/'state.json'));j.browser_bridge=Mock()
            j.handle('переключись на вкладку YouTube')
            self.assertEqual(j.browser_bridge.execute.call_args.args,('activate','youtube'))
            j.handle('закрий вкладку GitHub')
            self.assertEqual(j.browser_bridge.execute.call_args.args,('close','github'))
            j.handle('открой новую вкладку Google Docs')
            self.assertEqual(j.browser_bridge.execute.call_args.args,('open','https://docs.google.com/'))
if __name__=='__main__':unittest.main()
