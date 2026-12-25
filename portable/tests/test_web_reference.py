import json,unittest,threading
from unittest.mock import patch
from web_reference import request_url, results, fetch
from jarvis_core import parse
class RefTest(unittest.TestCase):
    def test_explicit_intent(self):
        self.assertEqual(parse('Джарвис узнай в интернете спектр света',True).kind,'reference')
        self.assertEqual(parse('как узнать в интернете спектр света').kind,'chat')
        self.assertEqual(parse('не ищи в интернете спектр света').kind,'chat')
    def test_query_safety(self):
        for v in ('мой адрес секрет','https://example.com','user@email.com','пароль 123456','документ /Users/name'):
            with self.assertRaises(ValueError):request_url(v)
        self.assertTrue(request_url('спектр света').startswith('https://ru.wikipedia.org/'))
        self.assertTrue(request_url('what is a rainbow').startswith('https://en.wikipedia.org/'))
    def test_sources(self):
        j={'query':{'search':[{'pageid':42,'title':'Example','snippet':'<span>plain</span> &amp; text','url':'http://evil.local'}, {'pageid':-2,'title':'bad','snippet':'bad'}]}}
        row=results(json.dumps(j).encode(),'en')[0]
        self.assertEqual(row.snippet,'plain & text')
        self.assertEqual(row.url,'https://en.wikipedia.org/?curid=42')
        self.assertEqual(len(results(json.dumps(j).encode(),'en')),1)
    def test_cancel(self):
        e=threading.Event();e.set()
        with patch('web_reference.urllib.request.build_opener') as opener:
            self.assertEqual(fetch('rainbow',e),'')
            opener.assert_not_called()
    def test_large(self):
        with self.assertRaises(ValueError):results(b' '*262145,'en')
if __name__=='__main__':unittest.main()
