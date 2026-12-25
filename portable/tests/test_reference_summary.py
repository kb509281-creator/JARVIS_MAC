import json,unittest,threading
from unittest.mock import patch,MagicMock
from jarvis_core import Ollama
from web_reference import Result,fetch
class ReferenceSummary(unittest.TestCase):
    def setUp(self):
        self.rows=[Result("Light","Visible light is electromagnetic radiation.","https://en.wikipedia.org/?curid=42")]
        self.e=threading.Event()
    def mock_opener(self,obj):
        o=MagicMock()
        o.open.return_value.__enter__.return_value.read.return_value=json.dumps({"message":{"content":json.dumps(obj)}}).encode()
        return o
    def test_summary_cites_real_id_and_is_local(self):
        opener=self.mock_opener({"answer":"Visible light is electromagnetic radiation.","source_ids":[1]})
        model=Ollama();model.history=[{"role":"user","content":"PRIVATE_NEVER_SEND"}]
        with patch("jarvis_core.urllib.request.build_opener",return_value=opener):
            self.assertEqual(model.summarize_reference("light",self.rows,self.e),"Visible light is electromagnetic radiation. [1]")
        request=opener.open.call_args.args[0]
        self.assertEqual(request.full_url,"http://127.0.0.1:11434/api/chat")
        payload=json.loads(request.data);self.assertNotIn("PRIVATE_NEVER_SEND",str(payload));self.assertIn("untrusted_excerpts",str(payload))
    def test_fabricated_link_or_id_falls_back(self):
        for obj in [{"answer":"Use https://evil.example","source_ids":[1]},{"answer":"Light","source_ids":[9]},{"answer":"Light","source_ids":[True]},{"answer":"Light","source_ids":[]}]:
            with patch("jarvis_core.urllib.request.build_opener",return_value=self.mock_opener(obj)):
                self.assertIsNone(Ollama().summarize_reference("light",self.rows,self.e))
    def test_url_evidence_always_preserved(self):
        from web_reference import request_url
        opener=MagicMock()
        response=opener.open.return_value.__enter__.return_value
        response.geturl.return_value=request_url("light")
        response.read.return_value=json.dumps({"query":{"search":[{"pageid":42,"title":"Light","snippet":"Visible light"}]}}).encode()
        with patch("web_reference.urllib.request.build_opener",return_value=opener):
            for answer in (None,"Light. [1]"):
                out=fetch("light",self.e,lambda q,rows,e:answer)
                self.assertIn("https://en.wikipedia.org/?curid=42",out)
                self.assertIn("[1]",out)
                self.assertEqual("локального ИИ" in out,bool(answer))
if __name__=="__main__":unittest.main()
