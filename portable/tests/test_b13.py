import json, tempfile, struct, threading, unittest
from pathlib import Path
from unittest.mock import patch, MagicMock
from jarvis_core import parse, Jarvis, State
from installed_apps import valid_name,exact,linux_entries,windows_entries
from vision_local import payload,analyze,BASE,MODEL

class B13(unittest.TestCase):
 def test_favorite_named_keeps_title(self):
  for s in ('включи трек Hands Up в любимых песнях','включи трек в любимых песнях Hands Up','включи трек Hands Up из моих любимых песен'):
   x=parse(s);self.assertEqual((x.kind,x.value),('favorite_track','Hands Up'))
 def test_mixed_favorites_not_catalog(self):
  with tempfile.TemporaryDirectory() as td:
   links=[];j=Jarvis(State(Path(td)/'state.json'),lambda u:links.append(u) or True)
   j.state.favorite_playlist='https://music.apple.com/pl/playlist/favorites/pl.abc'
   response=j.handle('включи трек Hands Up в любимых песнях')
   self.assertEqual(links,[j.state.favorite_playlist]);self.assertIn('вручную',response)
 def test_time_date_screen_and_negation(self):
  self.assertEqual(parse('который час').kind,'clock');self.assertEqual(parse('какое сегодня число').kind,'date')
  self.assertEqual(parse('посмотри на экран, что тут').kind,'screen_help')
  self.assertEqual(parse('не закрывай Telegram').kind,'chat')
  self.assertEqual(parse('как открыть Firefox?').kind,'chat')
 def test_paraphrases(self):
  for phrase,kind in [("откроешь мне Telegram?","open"),("закрий Firefox","close"),("open Firefox","open"),("запустишь программу Chrome?","open")]:self.assertEqual(parse(phrase).kind,kind)
 def test_friendly_app_name_only(self):
  for n in ('sudo','cmd','C:/Windows/cmd.exe','браузер и телеграм','закрой все','a;ls','a\nb'):self.assertFalse(valid_name(n),n)
  self.assertTrue(valid_name('Adobe Photoshop 2025'))
 def test_discovery_only_exact(self):
  with tempfile.TemporaryDirectory() as td:
   root=Path(td);a=root/'Photo Editor.lnk';a.write_bytes(b'')
   self.assertEqual(exact(windows_entries([root]),'Photo Editor').entry,a)
   b=root/'Sub';b.mkdir();(b/a.name).write_bytes(b'');self.assertIsNone(exact(windows_entries([root]),'Photo Editor'))
   (root/'foo.desktop').write_text('[Desktop Entry]\nType=Application\nName=Photo Editor\nExec=photo-editor\n')
   (root/'evil.desktop').write_text('[Desktop Entry]\nType=Application\nName=Terminal\nExec=bash\nTerminal=true\n')
   self.assertEqual([x.desktop_id for x in linux_entries([root])],['foo.desktop'])
 def test_local_vision_payload(self):
  with tempfile.TemporaryDirectory() as td:
   p=Path(td)/'test.png';p.write_bytes(b'\x89PNG\r\n\x1a\n'+b'\x00\x00\x00\x0dIHDR'+struct.pack('>II',5,5)+b'test')
   q=payload(p,'what is shown');self.assertEqual(q['model'],MODEL);self.assertEqual(q['keep_alive'],'0s');self.assertEqual(len(q['messages'][1]['images']),1)
   opener=MagicMock();opener.open.return_value.__enter__.return_value.read.return_value=json.dumps({'message':{'content':'Синтетический ответ'}}).encode()
   with patch('vision_local._opener',return_value=opener):
    self.assertEqual(analyze(p,'question',threading.Event()),'Синтетический ответ')
    req=opener.open.call_args[0][0];self.assertEqual(req.full_url,BASE+'/api/chat')
    self.assertIn('Только',json.dumps(q,ensure_ascii=False).replace('только','Только'))
   e=threading.Event();e.set();self.assertEqual(analyze(p,'question',e),'')
 def test_bad_image_rejected(self):
  with tempfile.TemporaryDirectory() as td:
   p=Path(td)/'secret.txt';p.write_text('secret');self.assertRaises(ValueError,payload,p,'question')
